// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

// OpenZeppelin Contracts
import {EIP712} from "openzeppelin-contracts/utils/cryptography/EIP712.sol";
import {ECDSA} from "openzeppelin-contracts/utils/cryptography/ECDSA.sol";

// Libraries
import {Nonces} from "./lib/Nonces.sol";

// Wrapped Assets Contracts
import {WrappedAssetV2} from "./WrappedAssetV2.sol";
import {MintLimiter} from "./MintLimiter.sol";

// Minimal interface to comply with the UniversalJITHook
import {IMinimalMerchantController} from "src/v4-hook/interfaces/IMinimalMerchantController.sol";

contract MerchantController is MintLimiter, EIP712, Nonces, IMinimalMerchantController {
    using ECDSA for bytes32;

    /* Types */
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

    /* Constants */
    bytes32 public constant MERCHANT_ROLE = keccak256("MERCHANT_ROLE");
    bytes32 public constant WITNESS_ROLE = keccak256("WITNESS_ROLE");
    bytes32 public constant EXECUTOR_ROLE = keccak256("EXECUTOR_ROLE");
    bytes32 public constant RESPONDER_ROLE = keccak256("RESPONDER_ROLE");

    uint48 internal constant ADMIN_TRANSFER_DELAY = 1 days;

    bytes internal constant OPERATION_TYPE = "Operation(uint8 opType,address asset,uint256 amount)";

    bytes internal constant REQUEST_TYPE =
        "Request(Operation[] operations,address account,uint256 expiration,uint256 nonce)";

    bytes32 internal constant OPERATION_TYPE_HASH = keccak256(abi.encodePacked(OPERATION_TYPE, REQUEST_TYPE));
    bytes32 internal constant REQUEST_TYPE_HASH = keccak256(abi.encodePacked(REQUEST_TYPE));

    uint256 public immutable WITNESS_THRESHOLD;
    address public immutable HOOK_ADDRESS;

    /* Errors */
    error AccountPaused();
    error AssetNotSupported();
    error InvalidRole();
    error InvalidWitnessCount();
    error InvalidWitnessThreshold();
    error NoOperations();
    error SignatureExpired();
    error SignatureTooFarInFuture();
    error ThresholdTooHigh();
    error ZeroAmount();
    error ZeroThreshold();
    error AssetNotActive();

    /* Events */
    event TokensBurnt(address indexed asset, address indexed burner, uint256 amount);
    event RequestProcessed(address indexed account, uint256 indexed nonce);
    event AssetWhitelistSet(address indexed asset, bool whitelist);
    event OracleSet(address indexed oracle);
    event PauseSet(address indexed account, bool paused);
    event EpochReset(address indexed account);

    /* Modifiers */
    modifier onlyHook() {
        _onlyHook();
        _;
    }

    /* Setup */
    constructor(address multisig, Operator[] memory operators, address[] memory assets, uint256[] memory prices, uint256 _witnessThreshold, address hookAddress)
        MintLimiter(ADMIN_TRANSFER_DELAY, multisig)
        EIP712("Universal Assets Merchant Controller", "2")
    {
        if (_witnessThreshold == 0) revert InvalidWitnessThreshold();
        WITNESS_THRESHOLD = _witnessThreshold;
        HOOK_ADDRESS = hookAddress;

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
        if (!_isAssetWhitelisted(asset)) revert AssetNotSupported();
        WrappedAssetV2(asset).mint(to, amount);
    }

    function adminBurn(address asset, address from, uint256 amount) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (!_isAssetWhitelisted(asset)) revert AssetNotSupported();
        WrappedAssetV2(asset).burn(from, amount);
    }

    /**
     *
     *     - HOOK FUNCTIONS -
     *
     */

     function mintFromHook(address asset, address to, uint256 amount) external onlyHook {
        // Calculate the value of the tokens to mint, this will revert if the asset is not whitelisted
        uint104 value = calculateMintValue(asset, amount);

        // Increase the minted amount for the actors involved
        _increaseMintValue(HOOK_ADDRESS, value);

        WrappedAssetV2(asset).mint(to, amount);
     }

     function burnFromHook(address asset, address from, uint256 amount) external onlyHook {
        if (!_isAssetActiveForActor(asset, HOOK_ADDRESS)) revert AssetNotActive();
        
        uint104 value = calculateMintValue(asset, amount);
        // Decrease the minted amount for the actors involved
        _decreaseMintValue(HOOK_ADDRESS, value);

        WrappedAssetV2(asset).burn(from, amount);
        emit TokensBurnt(asset, HOOK_ADDRESS, amount);
     }

    /**
     *
     *     - EXTERNAL VIEW FUNCTIONS -
     *
     */
    function isAssetWhitelisted(address asset) external view override(IMinimalMerchantController) returns (bool) {
        return _isAssetWhitelisted(asset);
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

        // Increase the minted amount for the actors involved
        _increaseMintValue(merchant, value);

        uint256 witnessesLength = witnesses.length;
        for (uint256 i = 0; i < witnessesLength; ++i) {
            _increaseMintValue(witnesses[i], value);
        }

        WrappedAssetV2(asset).mint(destination, amount);
    }

    function _burn(address asset, address account, uint256 amount) internal {
        // Currently we are burning from the merchant (account argument) so the merchant is the actor we need to check
        if (!_isAssetActiveForActor(asset, account)) revert AssetNotActive();

        uint104 value = calculateMintValue(asset, amount);
        // Decrease the minted amount for the actors involved
        _decreaseMintValue(account, value);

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

        _checkRole(MERCHANT_ROLE, merchant);
        _useUnorderedNonce(merchant, nonce);

        for (uint256 i = 0; i < witnessSig.length; ++i) {
            address witness = digest.recover(witnessSig[i]);
            _checkRole(WITNESS_ROLE, witness);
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
     *     - INTERNAL VIEW AND PURE FUNCTIONS -
     *
     */
    function _onlyHook() internal view {
        if (msg.sender != HOOK_ADDRESS) revert InvalidRole();
    }

    function _hashOperation(Operation memory op) internal pure returns (bytes32) {
        return keccak256(abi.encode(OPERATION_TYPE_HASH, op.opType, op.asset, op.amount));
    }

    function _validateOperation(Operation memory op) internal pure {
        if (op.amount == 0) revert ZeroAmount();
    }

}
