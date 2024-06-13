// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import {Initializable} from "openzeppelin-contracts-upgradeable/proxy/utils/Initializable.sol";
import {ERC20PermitUpgradeable} from
    "openzeppelin-contracts-upgradeable/token/ERC20/extensions/ERC20PermitUpgradeable.sol";
import {AccessControlDefaultAdminRulesUpgradeable} from
    "openzeppelin-contracts-upgradeable/access/extensions/AccessControlDefaultAdminRulesUpgradeable.sol";
import {MessageHashUtils} from "openzeppelin-contracts/utils/cryptography/MessageHashUtils.sol";
import {ECDSA} from "openzeppelin-contracts/utils/cryptography/ECDSA.sol";

contract WrappedAsset is Initializable, ERC20PermitUpgradeable, AccessControlDefaultAdminRulesUpgradeable {
    using MessageHashUtils for bytes32;
    using ECDSA for bytes32;

    event TokensBurnt(address indexed burner, uint256 amount);
    event BridgeInitiated(address indexed initiator, address indexed user, uint256 amount, uint256 destinationChain);

    error SignatureExpired();
    error ZeroAddress();
    error ZeroAmount();
    error CannotMintFromOtherAccounts();
    error CannotBurnOtherAccounts();
    error OperationNotWaiting();
    error MintLimitReached();
    error InvalidNonce();
    error InvalidRole();
    error InvalidUserSignature();
    error ChainNotSupported();
    error SameChain();
    error BlacklistedAddress();

    uint256 internal constant EPOCH_DURATION = 1 days;
    uint256 internal constant QUEUE_EXPIRATION = 3 days;
    uint48 internal constant ADMIN_TRANSFER_DELAY = 1 days;

    bytes32 public constant MINTER_ROLE = keccak256("MINTER_ROLE");
    bytes32 public constant BURNER_ROLE = keccak256("BURNER_ROLE");
    bytes32 public constant WITNESS_ROLE = keccak256("WITNESS_ROLE");
    bytes32 public constant EXECUTOR_ROLE = keccak256("EXECUTOR_ROLE");

    bytes internal constant OPERATION_TYPE = abi.encodePacked(
        "Operation(", "uint8 opType,", "address account,", "uint256 amount,", "uint256 expiration,", "uint256 nonce)"
    );
    bytes internal constant BRIDGE_OPERATION_TYPE = abi.encodePacked(
        "BridgeOperation(", "Operation operation," "uint256 originChain,", "uint256 destinationChain)", OPERATION_TYPE
    );

    bytes32 internal constant OPERATION_TYPE_HASH = keccak256(OPERATION_TYPE);
    bytes32 internal constant BRIDGE_OPERATION_TYPE_HASH = keccak256(BRIDGE_OPERATION_TYPE);

    enum OperationState {
        Unset,
        Waiting,
        Minted,
        Expired
    }

    enum OperationType {
        Mint,
        Burn,
        InitiateBridge,
        FinishBridge
    }

    struct Epoch {
        uint16 index;
        uint48 startTimestamp;
        uint192 minted;
    }

    struct Operation {
        OperationType opType;
        address account;
        uint256 amount;
        uint256 expiration;
        uint256 nonce;
    }

    struct BridgeOperation {
        Operation operation;
        uint256 originChain;
        uint256 destinationChain;
    }

    struct Operator {
        bytes32 role;
        address operator;
        uint256 limit;
    }

    mapping(address => Epoch) public lastEpoch;
    mapping(bytes32 => OperationState) public mintQueue;
    mapping(address => uint256) public mintLimit;
    mapping(uint256 => bool) public chainsWhitelist;
    mapping(address => bool) public userBlacklist;

    constructor() {
        _disableInitializers();
    }

    function initialize(
        string memory name_,
        string memory symbol_,
        address multisig,
        Operator[] calldata operators,
        uint256[] calldata chains
    ) external initializer {
        __AccessControlDefaultAdminRules_init(ADMIN_TRANSFER_DELAY, multisig);
        __ERC20_init(name_, symbol_);
        __ERC20Permit_init(name_);

        uint256 length = operators.length;
        for (uint256 i; i < length;) {
            if (operators[i].operator == address(0)) revert ZeroAddress();
            if (operators[i].role == MINTER_ROLE || operators[i].role == WITNESS_ROLE) {
                _grantRole(operators[i].role, operators[i].operator);
                _setMintLimit(operators[i].operator, operators[i].limit);
            } else if (operators[i].role == BURNER_ROLE) {
                _grantRole(operators[i].role, operators[i].operator);
            } else {
                revert InvalidRole();
            }
            unchecked {
                ++i;
            }
        }
        length = chains.length;
        for (uint256 i; i < length;) {
            _setChainWhitelist(chains[i], true);
            unchecked {
                ++i;
            }
        }
    }

    function mint(uint256 amount, uint256 expiration, bytes memory attestationSig)
        external
        onlyRole(MINTER_ROLE)
        returns (uint256)
    {
        Operation memory op = Operation(OperationType.Mint, msg.sender, amount, expiration, nonces(msg.sender));
        bytes32 digest = _validateAndHashOperation(op);

        address witness = _validateSignatureAndRole(digest, WITNESS_ROLE, attestationSig);

        _useNonce(msg.sender);

        return _mint(msg.sender, witness, amount);
    }

    function mint(
        address minter,
        uint256 amount,
        uint256 expiration,
        bytes memory minterSig,
        bytes memory attestationSig
    ) external returns (uint256) {
        Operation memory op = Operation(OperationType.Mint, minter, amount, expiration, nonces(minter));
        bytes32 digest = _validateAndHashOperation(op);

        address witness = _validateSignatureAndRole(digest, WITNESS_ROLE, attestationSig);
        address signerMint = _validateSignatureAndRole(digest, MINTER_ROLE, minterSig);
        if (signerMint != minter) {
            revert CannotMintFromOtherAccounts();
        }

        _useNonce(minter);

        return _mint(minter, witness, amount);
    }

    function burn(uint256 amount) external onlyRole(BURNER_ROLE) {
        _burn(msg.sender, amount);

        emit TokensBurnt(msg.sender, amount);
    }

    function burn(address burner, uint256 amount, uint256 expiration, bytes memory signature) external {
        Operation memory op = Operation(OperationType.Burn, burner, amount, expiration, nonces(burner));
        bytes32 digest = _validateAndHashOperation(op);

        address signer = _validateSignatureAndRole(digest, BURNER_ROLE, signature);
        if (signer != burner) {
            revert CannotBurnOtherAccounts();
        }

        _useNonce(burner);

        _burn(burner, amount);

        emit TokensBurnt(burner, amount);
    }

    function initiateBridge(
        address user,
        uint256 amount,
        uint256 destinationChain,
        uint256 expiration,
        bytes memory signature
    ) external onlyRole(BURNER_ROLE) {
        if (expiration < block.timestamp) revert SignatureExpired();
        if (amount == 0) revert ZeroAmount();
        if (destinationChain == block.chainid) revert SameChain();
        if (!chainsWhitelist[destinationChain]) revert ChainNotSupported();

        BridgeOperation memory op = BridgeOperation(
            Operation(OperationType.InitiateBridge, user, amount, expiration, nonces(user)),
            block.chainid,
            destinationChain
        );
        bytes32 digest = hash(op);

        address signer = digest.recover(signature);
        if (signer != user) {
            revert InvalidUserSignature();
        }

        _useNonce(user);

        _burn(user, amount);

        emit BridgeInitiated(msg.sender, user, amount, destinationChain);
    }

    function finishBridge(
        address user,
        address witness,
        uint256 amount,
        uint256 originChain,
        uint256 expiration,
        bytes memory signature
    ) external onlyRole(MINTER_ROLE) {
        if (expiration < block.timestamp) revert SignatureExpired();
        if (amount == 0) revert ZeroAmount();
        if (!chainsWhitelist[originChain]) revert ChainNotSupported();

        BridgeOperation memory op = BridgeOperation(
            Operation(OperationType.FinishBridge, user, amount, expiration, nonces(witness)), originChain, block.chainid
        );
        bytes32 digest = hash(op);

        address signer = digest.recover(signature);
        if (signer != witness) {
            revert InvalidUserSignature();
        }
        _checkRole(WITNESS_ROLE, witness);

        _useNonce(witness);

        _mint(user, amount);
    }

    function executeQueue(address minter, uint256 amount, uint256 timestamp) external onlyRole(EXECUTOR_ROLE) {
        bytes32 id = queueId(minter, amount, timestamp);

        if (mintQueue[id] != OperationState.Waiting) {
            revert OperationNotWaiting();
        }

        if (block.timestamp > timestamp + QUEUE_EXPIRATION) {
            mintQueue[id] = OperationState.Expired;
        }

        mintQueue[id] = OperationState.Minted;
        _mint(minter, amount);
    }

    function setMintLimit(address minter, uint256 amount) external onlyRole(DEFAULT_ADMIN_ROLE) {
        _setMintLimit(minter, amount);
    }

    function setChainWhitelist(uint256 chain, bool whitelist) external onlyRole(DEFAULT_ADMIN_ROLE) {
        _setChainWhitelist(chain, whitelist);
    }

    function _setMintLimit(address minter, uint256 amount) internal {
        mintLimit[minter] = amount;
    }

    function _setChainWhitelist(uint256 chain, bool whitelist) internal {
        chainsWhitelist[chain] = whitelist;
    }

    function setUserBlacklist(address user, bool blacklist) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (user == address(0)) revert ZeroAddress();
        userBlacklist[user] = blacklist;
    }

    function hash(Operation memory op) public view returns (bytes32) {
        return _hashTypedDataV4(
            keccak256(abi.encode(OPERATION_TYPE_HASH, op.opType, op.account, op.amount, op.expiration, op.nonce))
        );
    }

    function hash(BridgeOperation memory op) public view returns (bytes32) {
        bytes32 opHash = keccak256(
            abi.encode(
                OPERATION_TYPE_HASH,
                op.operation.opType,
                op.operation.account,
                op.operation.amount,
                op.operation.expiration,
                op.operation.nonce
            )
        );

        return _hashTypedDataV4(
            keccak256(abi.encode(BRIDGE_OPERATION_TYPE_HASH, opHash, op.originChain, op.destinationChain))
        );
    }

    function queueId(address minter, uint256 amount, uint256 timestamp) public pure returns (bytes32) {
        return keccak256(abi.encodePacked(minter, amount, timestamp));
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
        if (op.expiration < block.timestamp) revert SignatureExpired();
        if (op.amount == 0) revert ZeroAmount();

        return hash(op);
    }

    function _calculateMintLimit(address account, uint256 amount) internal returns (uint256) {
        Epoch memory epoch = lastEpoch[account];
        uint256 limitAmt = mintLimit[account];

        if ((block.timestamp - epoch.startTimestamp) % EPOCH_DURATION != 0) {
            // Create new epoch
            lastEpoch[account].index = epoch.index + 1;
            lastEpoch[account].startTimestamp = uint48(block.timestamp);
            lastEpoch[account].minted = uint192(amount);

            return amount;
        } else {
            if (amount + epoch.minted < limitAmt) {
                return limitAmt - epoch.minted;
            } else {
                return amount;
            }
        }
    }

    function _mint(address minter, address witness, uint256 amount) internal returns (uint256) {
        uint256 minterAmt = _calculateMintLimit(minter, amount);
        uint256 witnessAmt = _calculateMintLimit(witness, amount);

        // Mint the lowest amount of both.
        uint256 mintedAmt = minterAmt < witnessAmt ? minterAmt : witnessAmt;
        _mint(minter, mintedAmt);

        // Queue the remaining amount
        bytes32 id = queueId(minter, amount - mintedAmt, block.timestamp);
        mintQueue[id] = OperationState.Waiting;

        return mintedAmt;
    }

    function _update(address from, address to, uint256 value) internal override {
        if (userBlacklist[from] || userBlacklist[to]) revert BlacklistedAddress();
        super._update(from, to, value);
    }
}
