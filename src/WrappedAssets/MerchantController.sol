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
import {MerchantOracle} from "src/Oracle/MerchantOracle.sol";

contract MerchantController is AccessControlDefaultAdminRules, EIP712, NoncesUpgradeable, Initializable {
    using MessageHashUtils for bytes32;
    using ECDSA for bytes32;
    using SafeCast for uint256;

    event TokensBurnt(address indexed asset, address indexed burner, uint256 amount);
    event RequestProcessed(address indexed account, uint256 indexed nonce);
    event MintLimitSet(address indexed minter, uint256 limit);
    event AssetWhitelistSet(address indexed asset, bool whitelist);
    event OracleSet(address indexed oracle);
    event PauseSet(address indexed account, bool paused);
    event EpochReset(address indexed account);

    error AccountPaused();
    error AssetNotSupported();
    error InvalidRole();
    error MintLimitReached(uint256 limitValue, uint256 mintValue);
    error SignatureExpired();
    error SignatureTooFarInFuture();
    error ZeroAddress();
    error ZeroAmount();
    error NoOperations();
    error InvalidWitnessCount();
    error ZeroThreshold();
    error ThresholdTooHigh();

    enum OperationType {
        Mint,
        Burn
    }

    struct Epoch {
        uint48 startTimestamp;
        uint208 minted;
    }

    struct Request {
        Operation[] operations;
        address account;
        uint256 expiration;
        uint256 nonce;
    }

    struct Operation {
        OperationType opType;
        address asset;
        uint256 amount;
    }

    struct Operator {
        bytes32 role;
        address operator;
        uint256 limit;
    }

    bytes32 public constant MERCHANT_ROLE = keccak256("MERCHANT_ROLE");
    bytes32 public constant WITNESS_ROLE = keccak256("WITNESS_ROLE");
    bytes32 public constant EXECUTOR_ROLE = keccak256("EXECUTOR_ROLE");
    bytes32 public constant RESPONDER_ROLE = keccak256("RESPONDER_ROLE");

    uint256 public constant EPOCH_DURATION = 8 hours;
    uint48 internal constant ADMIN_TRANSFER_DELAY = 1 days;

    uint256 internal constant DECIMAL_PRECISION = 1e18;
    uint256 internal constant ORACLE_DECIMALS = 1e18;

    bytes internal constant OPERATION_TYPE = "Operation(uint8 opType,address asset,uint256 amount)";

    bytes internal constant REQUEST_TYPE =
        "Request(Operation[] operations,address account,uint256 expiration,uint256 nonce)";

    bytes32 internal constant OPERATION_TYPE_HASH = keccak256(abi.encodePacked(OPERATION_TYPE, REQUEST_TYPE));
    bytes32 internal constant REQUEST_TYPE_HASH = keccak256(abi.encodePacked(REQUEST_TYPE));

    address public immutable HOOK_ADDRESS;

    MerchantOracle public oracle;
    mapping(address => Epoch) public lastEpoch;
    mapping(address => uint256) public mintLimit;
    mapping(address => bool) public paused;
    mapping(address => bool) public assetsWhitelist;
    uint256 public witnessThreshold;

    modifier onlyHook() {
        if (msg.sender != HOOK_ADDRESS) revert InvalidRole();
        _;
    }

    /**
     *
     *     - SETUP -
     *
     */
    constructor(address multisig)
        AccessControlDefaultAdminRules(ADMIN_TRANSFER_DELAY, multisig)
        EIP712("Universal Assets Merchant Controller", "2")
    {}

    function initialize(
        address _oracle,
        Operator[] memory operators,
        address[] memory assets,
        uint256 _witnessThreshold
    ) external initializer {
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
        _setWitnessThreshold(_witnessThreshold);
    }

    /**
     *
     *     - CORE FUNCTION: REQUEST OPERATIONS -
     *
     */
    function request(Request memory req, bytes[] memory witnessSigs) external onlyRole(MERCHANT_ROLE) {
        address[] memory witnesses = _validateRequest(req, witnessSigs);
        uint256 length = req.operations.length;
        address merchant = req.account;
        uint256 nonce = req.nonce;

        for (uint256 i = 0; i < length; ++i) {
            Operation memory op = req.operations[i];
            if (op.opType == OperationType.Mint) {
                _mint(op.asset, merchant, witnesses, merchant, op.amount);
            } else if (op.opType == OperationType.Burn) {
                _burn(op.asset, merchant, op.amount);
            }
        }
        emit RequestProcessed(merchant, nonce);
    }

    /**
     *
     *     - MANAGERIAL FUNCTIONS -
     *
     */
    function adminMint(address asset, address to, uint256 amount) external onlyRole(DEFAULT_ADMIN_ROLE) {
        _checkWhitelistedAsset(asset);
        WrappedAssetV2(asset).mint(to, amount);
    }

    function adminBurn(address asset, address from, uint256 amount) external onlyRole(DEFAULT_ADMIN_ROLE) {
        _checkWhitelistedAsset(asset);
        WrappedAssetV2(asset).burn(from, amount);
    }

    /// @notice Pause an account from minting, burning or bridging in the case of a security incident with the given account
    /// @dev This function can only be called by an address with the responder role
    /// @param account The account to pause

    function pauseAccount(address account) external onlyRole(RESPONDER_ROLE) {
        _setPaused(account, true);
    }

    /// @notice Unpause an account that had been paused
    /// @dev This function can only be called by an address with the responder role
    /// @param account The account to unpause
    function unpauseAccount(address account) external onlyRole(RESPONDER_ROLE) {
        _setPaused(account, false);
    }

    /// @notice Override the epoch with a new one for a given account
    /// @dev This function can only be called by a multisig with Executor role on a non-paused account
    /// @param account The account to override the epoch for
    function resetEpoch(address account) external onlyRole(EXECUTOR_ROLE) {
        _checkNotPaused(account);
        if (!hasRole(MERCHANT_ROLE, account) && !hasRole(WITNESS_ROLE, account)) {
            revert InvalidRole();
        }

        lastEpoch[account] = Epoch({startTimestamp: block.timestamp.toUint48(), minted: uint208(0)});
        emit EpochReset(account);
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

    function setWitnessThreshold(uint256 threshold) external onlyRole(DEFAULT_ADMIN_ROLE) {
        _setWitnessThreshold(threshold);
    }

    /**
     *
     *     - HOOK FUNCTIONS -
     *
     */

     function mintFromHook(address asset, address to, uint256 amount) external onlyHook {
        _checkWhitelistedAsset(asset);
        WrappedAssetV2(asset).mint(to, amount);
     }

     function burnFromHook(address asset, address from, uint256 amount) external onlyHook {
        _checkWhitelistedAsset(asset);
        WrappedAssetV2(asset).burn(from, amount);
     }

    /**
     *
     *     - PUBLIC/EXTERNAL VIEW FUNCTIONS -
     *
     */
    function hashRequest(Request memory req) public view returns (bytes32) {
        bytes32[] memory operationHashes = new bytes32[](req.operations.length);
        uint256 length = req.operations.length;
        for (uint256 i = 0; i < length; ++i) {
            operationHashes[i] = _hashOperation(req.operations[i]);
        }
        return _hashTypedDataV4(
            keccak256(
                abi.encode(
                    REQUEST_TYPE_HASH,
                    keccak256(abi.encodePacked(operationHashes)),
                    req.account,
                    req.expiration,
                    req.nonce
                )
            )
        );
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

    /**
     *
     *     - INTERNAL STATE MODIFYING FUNCTIONS -
     *
     */
    function _setWitnessThreshold(uint256 threshold) internal {
        if (threshold == 0) revert ZeroThreshold();
        if (threshold >= 10) revert ThresholdTooHigh();
        witnessThreshold = threshold;
    }

    function _setPaused(address account, bool newState) internal {
        paused[account] = newState;
        emit PauseSet(account, newState);
    }

    function _setMintLimit(address minter, uint256 limit) internal {
        if (!hasRole(MERCHANT_ROLE, minter) && !hasRole(WITNESS_ROLE, minter)) revert InvalidRole();
        mintLimit[minter] = limit;
        emit MintLimitSet(minter, limit);
    }

    function _setAssetWhitelist(address asset, bool whitelist) internal {
        if (asset == address(0)) revert ZeroAddress();
        assetsWhitelist[asset] = whitelist;
        emit AssetWhitelistSet(asset, whitelist);
    }

    function _setOracle(address _oracle) internal {
        if (_oracle == address(0)) revert ZeroAddress();
        oracle = MerchantOracle(_oracle);
        emit OracleSet(_oracle);
    }

    function _mint(address asset, address minter, address[] memory witnesses, address destination, uint256 amount)
        internal
    {
        // Calculate the value of the tokens to mint
        uint256 value = _calculateMintValue(address(asset), minter, witnesses, amount);

        // Update the epochs with the amounts
        lastEpoch[minter].minted += value.toUint208();
        for (uint256 i = 0; i < witnesses.length; i++) {
            lastEpoch[witnesses[i]].minted += value.toUint208();
        }

        WrappedAssetV2(asset).mint(destination, amount);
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

    function _calculateMintValue(address asset, address minter, address[] memory witnesses, uint256 amount)
        internal
        returns (uint256)
    {
        uint256 usdValue = amountToUsd(address(asset), amount);

        if (usdValue == 0) revert ZeroAmount();

        uint256 mintVal = _calculateMintLimit(minter, usdValue);
        if (mintVal < usdValue) revert MintLimitReached(mintVal, usdValue);

        for (uint256 i = 0; i < witnesses.length; ++i) {
            uint256 witnessVal = _calculateMintLimit(witnesses[i], usdValue);
            if (witnessVal < usdValue) {
                revert MintLimitReached(witnessVal, usdValue);
            }
        }
        return usdValue;
    }

    function _validateRequest(Request memory req, bytes[] memory witnessSig) internal returns (address[] memory) {
        uint256 operationsLength = req.operations.length;
        uint256 witnessLength = witnessSig.length;
        bytes32 digest = hashRequest(req);
        uint256 nonce = req.nonce;
        address merchant = req.account;
        address[] memory witnesses = new address[](witnessLength);

        if (req.expiration < block.timestamp) revert SignatureExpired();
        if (req.expiration > block.timestamp + EPOCH_DURATION) revert SignatureTooFarInFuture();
        if (witnessLength != witnessThreshold) revert InvalidWitnessCount();
        if (operationsLength == 0) revert NoOperations();

        _checkRoleAndPaused(merchant, MERCHANT_ROLE);
        _useUnorderedNonce(merchant, nonce);

        for (uint256 i = 0; i < witnessSig.length; ++i) {
            address witness = digest.recover(witnessSig[i]);
            _checkRoleAndPaused(witness, WITNESS_ROLE);
            _useUnorderedNonce(witness, nonce); // Ensure uniqueness of witnesses
            witnesses[i] = witness;
        }

        for (uint256 i = 0; i < operationsLength; ++i) {
            Operation memory op = req.operations[i];
            _validateOperation(op);
        }
        return witnesses;
    }

    /**
     *
     *     - INTERNAL VIEW FUNCTIONS -
     *
     */
    function _validateOperation(Operation memory op) internal view {
        if (op.amount == 0) revert ZeroAmount();
        _checkWhitelistedAsset(op.asset);
    }

    function _checkNotPaused(address account) internal view {
        if (paused[account]) revert AccountPaused();
    }

    function _checkRoleAndPaused(address account, bytes32 role) internal view {
        _checkRole(role, account);
        _checkNotPaused(account);
    }

    function _checkWhitelistedAsset(address asset) internal view {
        if (!assetsWhitelist[asset]) revert AssetNotSupported();
    }

    function _hashOperation(Operation memory op) internal view returns (bytes32) {
        return keccak256(abi.encode(OPERATION_TYPE_HASH, op.opType, op.asset, op.amount));
    }
}
