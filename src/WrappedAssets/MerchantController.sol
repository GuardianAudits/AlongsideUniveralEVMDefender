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
import {Nonces} from "src/libs/Nonces.sol";
import {WrappedAssetV2} from "src/WrappedAssets/WrappedAssetV2.sol";
import {MintLimiter} from "src/WrappedAssets/MintLimiter.sol";

contract MerchantController is MintLimiter, EIP712, Nonces {
    using MessageHashUtils for bytes32;
    using ECDSA for bytes32;
    using SafeCast for uint256;

    event TokensBurnt(address indexed asset, address indexed burner, uint256 amount);
    event RequestProcessed(address indexed account, uint256 indexed nonce);

    event AssetWhitelistSet(address indexed asset, bool whitelist);
    event OracleSet(address indexed oracle);
    event PauseSet(address indexed account, bool paused);
    event EpochReset(address indexed account);

    error AccountPaused();
    error AssetNotSupported();
    error InvalidRole();

    error SignatureExpired();
    error SignatureTooFarInFuture();
    error ZeroAmount();
    error NoOperations();
    error InvalidWitnessCount();
    error ZeroThreshold();
    error ThresholdTooHigh();

    enum OperationType {
        Mint,
        Burn
    }

    struct Operation {
        OperationType opType;
        address asset;
        uint256 amount;
    }

    struct Request {
        Operation[] operations;
        address account;
        uint256 expiration;
        uint256 nonce;
    }
    
    struct Operator {
        bytes32 role;
        address operator;
        uint104 mintLimit;
    }

    bytes32 public constant MERCHANT_ROLE = keccak256("MERCHANT_ROLE");
    bytes32 public constant WITNESS_ROLE = keccak256("WITNESS_ROLE");
    bytes32 public constant EXECUTOR_ROLE = keccak256("EXECUTOR_ROLE");
    bytes32 public constant RESPONDER_ROLE = keccak256("RESPONDER_ROLE");

    uint256 public constant WITNESS_THRESHOLD = 1;

    uint48 internal constant ADMIN_TRANSFER_DELAY = 1 days;

    bytes internal constant OPERATION_TYPE = "Operation(uint8 opType,address asset,uint256 amount)";

    bytes internal constant REQUEST_TYPE =
        "Request(Operation[] operations,address account,uint256 expiration,uint256 nonce)";

    bytes32 internal constant OPERATION_TYPE_HASH = keccak256(abi.encodePacked(OPERATION_TYPE, REQUEST_TYPE));
    bytes32 internal constant REQUEST_TYPE_HASH = keccak256(abi.encodePacked(REQUEST_TYPE));

    address public immutable HOOK_ADDRESS;

    mapping(address => Epoch) public lastEpoch;
    mapping(address => uint256) public mintLimit;
    mapping(address => bool) public paused;
    mapping(address => bool) public assetsWhitelist;

    modifier onlyHook() {
        if (msg.sender != HOOK_ADDRESS) revert InvalidRole();
        _;
    }

    /**
     *
     *     - SETUP -
     *
     */
    constructor(address multisig, Operator[] memory operators, address[] memory assets, uint256[] memory prices, uint256 _witnessThreshold)
        MintLimiter(ADMIN_TRANSFER_DELAY, multisig)
        EIP712("Universal Assets Merchant Controller", "2")
    {
        uint256 length = operators.length;
        for (uint256 i = 0; i < length; ++i) {
            Operator memory operator = operators[i];
            if (operator.operator == address(0)) revert ZeroAddress();

            _grantRole(operator.role, operator.operator);
            if (operator.role == MERCHANT_ROLE || operator.role == WITNESS_ROLE) {
                _setActorMintLimit(operator.operator, operator.mintLimit);
            }
        }

        _setMintLimitPrices(assets, prices);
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
                _mint(op.asset, merchant, op.amount, merchant, witnesses);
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
     *     - PUBLIC VIEW FUNCTIONS -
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

    /**
     *
     *     - INTERNAL STATE MODIFYING FUNCTIONS -
     *
     */

    function _mint(address asset, address destination, uint256 amount, address merchant, address[] memory witnesses)
        internal
    {
        // Calculate the value of the tokens to mint, this will revert if the asset is not whitelisted
        uint104 value = calculateMintValue(asset, amount);

        // Increase the minted amount for the actors invovlved
        _increaseMintValue(merchant, value);

        uint256 witnessesLength = witnesses.length;
        for (uint256 i = 0; i < witnessesLength; ++i) {
            _increaseMintValue(witnesses[i], value);
        }

        WrappedAssetV2(asset).mint(destination, amount);
    }

    function _burn(address asset, address account, uint256 amount) internal {
        WrappedAssetV2(asset).burn(account, amount);
        emit TokensBurnt(asset, account, amount);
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
        if (witnessLength != WITNESS_THRESHOLD) revert InvalidWitnessCount();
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

    function _checkRoleAndPaused(address account, bytes32 role) internal view {
        _checkRole(role, account);
    }

    function _checkWhitelistedAsset(address asset) internal view {
        if (!assetsWhitelist[asset]) revert AssetNotSupported();
    }

    function _hashOperation(Operation memory op) internal view returns (bytes32) {
        return keccak256(abi.encode(OPERATION_TYPE_HASH, op.opType, op.asset, op.amount));
    }
}
