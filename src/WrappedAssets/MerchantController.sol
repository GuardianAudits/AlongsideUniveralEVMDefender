// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import {AccessControlDefaultAdminRules} from
    "openzeppelin-contracts/access/extensions/AccessControlDefaultAdminRules.sol";
import {EIP712} from "openzeppelin-contracts/utils/cryptography/EIP712.sol";
import {ECDSA} from "openzeppelin-contracts/utils/cryptography/ECDSA.sol";
import {MessageHashUtils} from "openzeppelin-contracts/utils/cryptography/MessageHashUtils.sol";
import {SafeCast} from "openzeppelin-contracts/utils/math/SafeCast.sol";
import {Math} from "openzeppelin-contracts/utils/math/Math.sol";
import {Initializable} from "openzeppelin-contracts/proxy/utils/Initializable.sol";

import {IERC20} from "openzeppelin-contracts/token/ERC20/IERC20.sol";

import {NoncesUpgradeable} from "src/libs/NoncesUpgradeable.sol";

import {WrappedAssetV2} from "src/WrappedAssets/WrappedAssetV2.sol";
import {UniversalOracle} from "src/Oracle/UniversalOracle.sol";
import {MerchantL2} from "src/Merchant/MerchantL2.sol";

import {
    ExclusiveDutchOrderLib,
    ExclusiveDutchOrder,
    DutchInput,
    DutchOutput
} from "UniswapX/src/lib/ExclusiveDutchOrderLib.sol";

contract MerchantController is AccessControlDefaultAdminRules, EIP712, NoncesUpgradeable, Initializable {
    using MessageHashUtils for bytes32;
    using ECDSA for bytes32;
    using SafeCast for uint256;

    event TokensBurnt(address indexed asset, address indexed burner, uint256 amount);

    error AccountPaused();
    error AssetNotSupported();
    error CannotMintFromOtherAccounts();
    error CannotBurnFromOtherAccounts();
    error ChainNotSupported();
    error InvalidFee();
    error InvalidRole();
    error InvalidOrderOutput();
    error InvalidOrderInputToken();
    error InvalidOrderOutputToken();
    error MintLimitReached(uint256 limitValue, uint256 mintValue);
    error SameChain();
    error SignatureExpired();
    error SignerIsNotWitness();
    error ZeroAddress();
    error ZeroAmount();

    enum OperationState {
        Unset,
        Waiting,
        Minted,
        Expired
    }

    enum OperationType {
        Mint,
        Burn
    }

    struct Epoch {
        uint48 startTimestamp;
        uint208 minted;
    }

    struct Operation {
        OperationType opType;
        address asset;
        address account;
        uint256 amount;
        uint256 expiration;
        uint256 nonce;
    }

    struct Operator {
        bytes32 role;
        address operator;
        uint256 limit;
    }

    bytes32 public constant MERCHANT_ROLE = keccak256("MERCHANT_ROLE");
    bytes32 public constant WITNESS_ROLE = keccak256("WITNESS_ROLE");
    bytes32 public constant RELAYER_ROLE = keccak256("RELAYER_ROLE");
    bytes32 public constant EXECUTOR_ROLE = keccak256("EXECUTOR_ROLE");
    bytes32 public constant RESPONDER_ROLE = keccak256("RESPONDER_ROLE");

    uint256 public constant EPOCH_DURATION = 8 hours;
    uint48 internal constant ADMIN_TRANSFER_DELAY = 1 days;

    uint256 internal constant DECIMAL_PRECISION = 1e18;
    uint256 internal constant ORACLE_DECIMALS = 1e18;

    bytes internal constant OPERATION_TYPE = abi.encodePacked(
        "Operation(",
        "uint8 opType,",
        "address asset,",
        "address account,",
        "uint256 amount,",
        "uint256 expiration,",
        "uint256 nonce)"
    );
    bytes32 internal constant OPERATION_TYPE_HASH = keccak256(OPERATION_TYPE);

    bytes internal constant RELAY_BRIDGE_TYPE = abi.encodePacked("BridgeRelay(address destination,bytes data,uint256 deadline,uint256 nonce)");
    bytes32 public constant RELAY_BRIDGE_TYPE_HASH = keccak256(RELAY_BRIDGE_TYPE);

    UniversalOracle public oracle;
    mapping(address => Epoch) public lastEpoch;
    mapping(address => uint256) public mintLimit;
    mapping(address => bool) public paused;
    mapping(address => bool) public assetsWhitelist;

    IERC20 public usdc;

    mapping(address => mapping(uint256 => uint256)) private nonceBitmap;

    modifier notPaused(address account) {
        _checkNotPaused(account);
        _;
    }

    modifier whitelistedAsset(address asset) {
        if (!assetsWhitelist[asset]) revert AssetNotSupported();
        _;
    }

    constructor(address multisig)
        AccessControlDefaultAdminRules(ADMIN_TRANSFER_DELAY, multisig)
        EIP712("Universal Assets Merchant Controller", "1")
    {}

    function initialize(address _oracle, address _usdc, Operator[] memory operators, address[] memory assets) external initializer {
        if (_usdc == address(0)) revert ZeroAddress();
        usdc = IERC20(_usdc);

        _setOracle(_oracle);

        uint256 length = operators.length;
        for (uint256 i = 0; i < length; ++i) {
            Operator memory operator = operators[i];
            if (operator.operator == address(0)) revert ZeroAddress();

            _grantRole(operator.role, operator.operator);
            if (operator.role == MERCHANT_ROLE || operator.role == WITNESS_ROLE) {
                _setMintLimit(operator.operator, operator.limit);
            }
        }

        length = assets.length;
        for (uint256 i = 0; i < length; ++i) {
            _setAssetWhitelist(assets[i], true);
        }
    }

    function mintAndSell(
        bytes memory order,
        bytes memory witnessSig,
        bytes memory merchantSig,
        bytes memory userSig
    ) external onlyRole(RELAYER_ROLE) notPaused(msg.sender) {
        ExclusiveDutchOrder memory exclusiveDutchOrder = abi.decode(order, (ExclusiveDutchOrder));

        // Validate the order and get the merchant
        (address witness, MerchantL2 merchant) = _validateOrderAndAttestation(exclusiveDutchOrder, witnessSig);

        // Validate the input token
        DutchInput memory input = exclusiveDutchOrder.input;
        if (address(input.token) != address(usdc)) revert InvalidOrderInputToken();

        // Validate the output token
        DutchOutput memory output = exclusiveDutchOrder.outputs[0];
        _checkWhitelistedAsset(address(output.token));

        // Mint the tokens
        _mint(output.token, address(merchant), witness, address(merchant), output.startAmount);

        // Call the merchant to execute the order
        merchant.executeOrder(exclusiveDutchOrder, merchantSig, userSig);
    }

    /// @notice Buy wrapped asset tokens and burn them
    /// @dev This function can only be called by a non-paused relayer account
    /// @param order The order to execute
    /// @param witnessSig The signature of the witness
    /// @param merchantSig The signature of the merchant
    /// @param userSig The signature of the user
    function buyAndBurn(
        bytes memory order,
        bytes memory witnessSig,
        bytes memory merchantSig,
        bytes memory userSig
    ) external onlyRole(RELAYER_ROLE) notPaused(msg.sender) {
        ExclusiveDutchOrder memory exclusiveDutchOrder = abi.decode(order, (ExclusiveDutchOrder));

        // Validate the order and get the merchant
        (, MerchantL2 merchant) = _validateOrderAndAttestation(exclusiveDutchOrder, witnessSig);

        // Validate the input token
        DutchInput memory input = exclusiveDutchOrder.input;
        _checkWhitelistedAsset(address(input.token));

        // Validate the output token
        DutchOutput memory output = exclusiveDutchOrder.outputs[0];
        if (output.token != address(usdc)) revert InvalidOrderOutputToken();

        // Call the merchant to execute the order
        merchant.executeOrder(exclusiveDutchOrder, merchantSig, userSig);

        // Burn the tokens
        _burn(address(input.token), address(merchant), input.startAmount);
    }

    function bridgeRelay(
        address merchant,
        address destination,
        bytes memory data,
        uint256 deadline,
        uint256 nonce,
        bytes memory witnessSig,
        bytes memory merchantSig
    ) external onlyRole(RELAYER_ROLE) notPaused(msg.sender) {
        bytes32 digest = _hashTypedDataV4(keccak256(abi.encode(RELAY_BRIDGE_TYPE_HASH, destination, keccak256(data), deadline, nonce)));
        address witness = ECDSA.recover(digest, witnessSig);

        _checkRoleAndPaused(witness, WITNESS_ROLE);
        _checkRoleAndPaused(merchant, MERCHANT_ROLE);
        _useUnorderedNonce(witness, nonce);

        MerchantL2(merchant).bridgeRelay(destination, data, deadline, nonce, merchantSig);
    }

    /// @notice Pause an account from minting, burning or bridging in the case of a security incident with the given account
    /// @dev This function can only be called by an address with the responder role
    /// @param account The account to pause
    function pauseAccount(address account) external onlyRole(RESPONDER_ROLE) {
        paused[account] = true;
    }

    /// @notice Unpause an account that had been paused
    /// @dev This function can only be called by an address with the responder role
    /// @param account The account to unpause
    function unpauseAccount(address account) external onlyRole(RESPONDER_ROLE) {
        paused[account] = false;
    }

    /// @notice Override the epoch with a new one for a given account
    /// @dev This function can only be called by a multisig with Executor role on a non-paused account
    /// @param account The account to override the epoch for
    function resetEpoch(address account) external onlyRole(EXECUTOR_ROLE) notPaused(account) {
        if (!hasRole(MERCHANT_ROLE, account) && !hasRole(WITNESS_ROLE, account)) {
            revert InvalidRole();
        }

        lastEpoch[account] = Epoch({startTimestamp: block.timestamp.toUint48(), minted: uint208(0)});
    }

    function setOracle(address _oracle) external onlyRole(DEFAULT_ADMIN_ROLE) {
        _setOracle(_oracle);
    }

    function setAssetWhitelist(address asset, bool whitelist) external onlyRole(DEFAULT_ADMIN_ROLE) {
        _setAssetWhitelist(asset, whitelist);
    }

    function setAssetsWhitelist(address[] memory assets, bool whitelist) external onlyRole(DEFAULT_ADMIN_ROLE) {
        uint256 length = assets.length;
        for (uint256 i; i < length; ++i) {
            _setAssetWhitelist(assets[i], whitelist);
        }
    }

    function setMintLimit(address account, uint256 limit) external onlyRole(DEFAULT_ADMIN_ROLE) {
        _setMintLimit(account, limit);
    }

    function getMintedAmountLastEpoch(address account) external view returns (uint256) {
        if ((block.timestamp - lastEpoch[account].startTimestamp) / EPOCH_DURATION != 0) {
            return 0;
        } else {
            return lastEpoch[account].minted;
        }
    }

    function getRemainingMintLimit(address account) external view returns (uint256) {
        uint256 limitVal = mintLimit[account];
        if ((block.timestamp - lastEpoch[account].startTimestamp) / EPOCH_DURATION != 0) {
            return limitVal;
        } else {
            uint256 mintedAmt = lastEpoch[account].minted;

            if (limitVal > mintedAmt) {
                return limitVal - mintedAmt;
            } else {
                return 0;
            }
        }
    }

    function amountToUsd(address asset, uint256 amount) public view returns (uint256) {
        return Math.mulDiv(oracle.getLatestPrice(asset), amount, ORACLE_DECIMALS);
    }

    function usdToAmount(address asset, uint256 usdValue) public view returns (uint256) {
        return Math.mulDiv(usdValue, ORACLE_DECIMALS, oracle.getLatestPrice(asset));
    }

    function hash(Operation memory op) public view returns (bytes32) {
        return _hashTypedDataV4(
            keccak256(
                abi.encode(OPERATION_TYPE_HASH, op.opType, op.asset, op.account, op.amount, op.expiration, op.nonce)
            )
        );
    }

    function _setMintLimit(address minter, uint256 limit) internal {
        if (!hasRole(MERCHANT_ROLE, minter) && !hasRole(WITNESS_ROLE, minter)) revert InvalidRole();
        mintLimit[minter] = limit;
    }

    function _setAssetWhitelist(address asset, bool whitelist) internal {
        if (asset == address(0)) revert ZeroAddress();
        assetsWhitelist[asset] = whitelist;
    }

    function _setOracle(address _oracle) internal {
        if (_oracle == address(0)) revert ZeroAddress();
        oracle = UniversalOracle(_oracle);
    }

    function _checkNotPaused(address account) internal view {
        if (paused[account]) revert AccountPaused();
    }

    function _validateSignatureAndRole(bytes32 digest, bytes32 role, bytes memory signature)
        internal
        view
        returns (address signer)
    {
        signer = digest.recover(signature);
        _checkRole(role, signer);
    }

    function _validateAndHashOperation(Operation memory op) internal view returns (bytes32) {
        if (op.expiration <= block.timestamp) revert SignatureExpired();
        if (op.amount == 0) revert ZeroAmount();

        return hash(op);
    }


    function _mint(address asset, address minter, address witness, address destination, uint256 amount)
        internal
    {
        // Calculate the value of the tokens to mint
        uint256 value = _calculateMintValue(address(asset), minter, witness, amount);

        // Update the epochs with the amounts
        lastEpoch[minter].minted += value.toUint208();
        lastEpoch[witness].minted += value.toUint208();

        WrappedAssetV2(asset).mint(destination, amount);
    }


    function _calculateMintValue(address asset, address minter, address witness, uint256 amount)
        internal
        returns (uint256)
    {
        uint256 usdValue = amountToUsd(address(asset), amount);

        uint256 minterVal = _calculateMintLimit(minter, usdValue);
        uint256 witnessVal = _calculateMintLimit(witness, usdValue);

        // Mint the lowest amount of both.
        uint256 mintVal = Math.min(minterVal, witnessVal);
        if (mintVal == usdValue) {
            return mintVal;
        } else {
            revert MintLimitReached(mintVal, usdValue);
        }
    }

    function _calculateMintLimit(address account, uint256 value) internal returns (uint256) {
        Epoch memory epoch = lastEpoch[account];
        uint256 limitVal = mintLimit[account];

        // If the epoch is over, reset it
        if ((block.timestamp - epoch.startTimestamp) / EPOCH_DURATION != 0) {
            // Create new epoch
            lastEpoch[account].startTimestamp = block.timestamp.toUint48();
            lastEpoch[account].minted = 0;

            // If the value to mint is below the limit, return the value
            if (value <= limitVal) {
                return value;
            } else {
                // Otherwise, return the limit
                return limitVal;
            }
        } else {
            // If there is an existing epoch
            // Check if the value to mint + the minted value is greater than the limit
            if (value + epoch.minted > limitVal) {
                if (epoch.minted < limitVal) {
                    return limitVal - epoch.minted;
                } else {
                    return 0;
                }
            } else {
                return value;
            }
        }
    }

    function _burn(address asset, address account, uint256 amount) internal {
        WrappedAssetV2(asset).burn(account, amount);

        emit TokensBurnt(asset, account, amount);
    }

    function _validateOrderAndAttestation(ExclusiveDutchOrder memory order, bytes memory witnessSig) internal returns (address, MerchantL2) {
        if (order.outputs.length != 1) revert InvalidOrderOutput();

        bytes32 digest = ExclusiveDutchOrderLib.hash(order);
        address witness = ECDSA.recover(digest, witnessSig);

        _checkRoleAndPaused(witness, WITNESS_ROLE);
        _checkRoleAndPaused(order.exclusiveFiller, MERCHANT_ROLE);
        _useUnorderedNonce(witness, order.info.nonce);

        return (witness, MerchantL2(order.exclusiveFiller));
    }

    function _checkRoleAndPaused(address account, bytes32 role) internal view {
        _checkRole(role, account);
        _checkNotPaused(account);
    }

    function _checkPaused(address account) internal view {
        if (paused[account]) revert AccountPaused();
    }

    function _checkWhitelistedAsset(address asset) internal view {
        if (!assetsWhitelist[asset]) revert AssetNotSupported();
    }
}
