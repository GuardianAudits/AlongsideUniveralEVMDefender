// SPDX-License-Identifier: GNU GPLv3
pragma solidity 0.8.25;

import {Initializable} from "openzeppelin-contracts-upgradeable/proxy/utils/Initializable.sol";
import {ERC20PermitUpgradeable} from
    "openzeppelin-contracts-upgradeable/token/ERC20/extensions/ERC20PermitUpgradeable.sol";
import {AccessControlDefaultAdminRulesUpgradeable} from
    "openzeppelin-contracts-upgradeable/access/extensions/AccessControlDefaultAdminRulesUpgradeable.sol";
import {MessageHashUtils} from "openzeppelin-contracts/utils/cryptography/MessageHashUtils.sol";
import {ECDSA} from "openzeppelin-contracts/utils/cryptography/ECDSA.sol";
import {SafeCast} from "openzeppelin-contracts/utils/math/SafeCast.sol";

/// @title Wrapped Asset Contract
/// @author Alongside
contract WrappedAsset is Initializable, ERC20PermitUpgradeable, AccessControlDefaultAdminRulesUpgradeable {
    using MessageHashUtils for bytes32;
    using ECDSA for bytes32;
    using SafeCast for uint256;

    event MintQueued(address indexed minter, uint256 amount, uint256 timestamp, bytes32 predecessor);
    event TokensBurnt(address indexed burner, uint256 amount);
    event BridgeInitiated(
        address indexed initiator, address indexed user, uint256 amount, uint256 fee, uint256 destinationChain
    );

    error BlacklistedAddress();
    error BridgeMinterLimitSurpassed(address account);
    error CannotBurnFromOtherAccounts();
    error CannotMintFromOtherAccounts();
    error ChainNotSupported();
    error InvalidFee();
    error InvalidRole();
    error OperationAlreadyMinted();
    error OperationDoesNotExist();
    error OperationExpired();
    error SameChain();
    error SignatureExpired();
    error SignerIsNotWitness();
    error ZeroAddress();
    error ZeroAmount();
    error AccountPaused();

    uint256 public constant EPOCH_DURATION = 8 hours;
    uint256 public constant QUEUE_EXPIRATION = 3 days;
    uint48 internal constant ADMIN_TRANSFER_DELAY = 1 days;

    bytes32 public constant MINTER_ROLE = keccak256("MINTER_ROLE");
    bytes32 public constant BURNER_ROLE = keccak256("BURNER_ROLE");
    bytes32 public constant WITNESS_ROLE = keccak256("WITNESS_ROLE");
    bytes32 public constant EXECUTOR_ROLE = keccak256("EXECUTOR_ROLE");
    bytes32 public constant RESPONDER_ROLE = keccak256("RESPONDER_ROLE");

    bytes internal constant OPERATION_TYPE = abi.encodePacked(
        "Operation(", "uint8 opType,", "address account,", "uint256 amount,", "uint256 expiration,", "uint256 nonce)"
    );
    bytes internal constant BRIDGE_OPERATION_TYPE = abi.encodePacked(
        "BridgeOperation(",
        "Operation operation,",
        "uint256 fee,",
        "uint256 originChain,",
        "uint256 destinationChain)",
        OPERATION_TYPE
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
        uint48 startTimestamp;
        uint208 minted;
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
        uint256 fee;
        uint256 originChain;
        uint256 destinationChain;
    }

    struct Operator {
        bytes32 role;
        address operator;
        uint256 limit;
    }

    mapping(address => Epoch) public lastEpoch;
    mapping(bytes32 => OperationState) internal mintQueueState;
    mapping(address => uint256) public mintLimit;
    mapping(uint256 => bool) public chainsWhitelist;
    mapping(address => bool) public userBlacklist;

    bytes32 public mintQueueTail;

    mapping(address => bool) public paused;

    modifier notPaused(address account) {
        _checkNotPaused(account);
        _;
    }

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
        for (uint256 i; i < length; ++i) {
            if (operators[i].operator == address(0)) revert ZeroAddress();
            if (operators[i].role == MINTER_ROLE || operators[i].role == WITNESS_ROLE) {
                _grantRole(operators[i].role, operators[i].operator);
                _setMintLimit(operators[i].operator, operators[i].limit);
            } else if (operators[i].role == BURNER_ROLE || operators[i].role == EXECUTOR_ROLE) {
                _grantRole(operators[i].role, operators[i].operator);
            } else {
                revert InvalidRole();
            }
        }
        length = chains.length;
        for (uint256 i; i < length; ++i) {
            _setChainWhitelist(chains[i], true);
        }
    }

    /*
        - EXTERNAL FUNCTIONS -
    */

    /// @notice Mint wrapped asset tokens by a minter
    /// @dev This function can only be called by a non-paused account with Minter role and requires a valid attestation signature
    /// @param amount The amount of tokens to mint
    /// @param expiration The expiration of the sinagture
    /// @param attestationSig The signature provided by the attestation service
    /// @return Amount of tokens minted
    function mint(uint256 amount, uint256 expiration, bytes memory attestationSig)
        external
        onlyRole(MINTER_ROLE)
        notPaused(msg.sender)
        returns (uint256)
    {
        Operation memory op = Operation(OperationType.Mint, msg.sender, amount, expiration, nonces(msg.sender));
        bytes32 digest = _validateAndHashOperation(op);

        address witness = _validateSignatureAndRole(digest, WITNESS_ROLE, attestationSig);
        _checkNotPaused(witness);

        _useNonce(msg.sender);

        return _mint(msg.sender, witness, amount);
    }

    /// @notice Mint wrapped asset tokens with the signature from a minter
    /// @dev This function can be called by anyone but requires a valid signature from a non-paused minter and witness
    /// @param minter The address of the minter account
    /// @param amount The amount of tokens to mint
    /// @param expiration The expiration of the sinagtures
    /// @param minterSig The signature provided by the minter account
    /// @param attestationSig The signature provided by the attestation service
    /// @return Amount of tokens minted.
    function mint(
        address minter,
        uint256 amount,
        uint256 expiration,
        bytes memory minterSig,
        bytes memory attestationSig
    ) external notPaused(minter) returns (uint256) {
        Operation memory op = Operation(OperationType.Mint, minter, amount, expiration, nonces(minter));
        bytes32 digest = _validateAndHashOperation(op);

        address witness = _validateSignatureAndRole(digest, WITNESS_ROLE, attestationSig);
        _checkNotPaused(witness);

        address signerMint = _validateSignatureAndRole(digest, MINTER_ROLE, minterSig);
        if (signerMint != minter) {
            revert CannotMintFromOtherAccounts();
        }

        _useNonce(minter);

        return _mint(minter, witness, amount);
    }

    /// @notice Burn wrapped asset tokens
    /// @dev This function can only be called by a non-paused account with Burner role
    /// @param amount The amount of tokens to burn
    function burn(uint256 amount) external onlyRole(BURNER_ROLE) notPaused(msg.sender) {
        _burn(msg.sender, amount);

        emit TokensBurnt(msg.sender, amount);
    }

    /// @notice Burn wrapped asset tokens with the signature from a burner.
    /// @dev This function can be called by anyone with a valid signature from a non-paused burner
    /// @param burner The address of the account with the burner role
    /// @param amount The amount of tokens to burn
    /// @param expiration The expiration of the signature
    /// @param signature The signature provided by the burner account
    function burn(address burner, uint256 amount, uint256 expiration, bytes memory signature)
        external
        notPaused(burner)
    {
        Operation memory op = Operation(OperationType.Burn, burner, amount, expiration, nonces(burner));
        bytes32 digest = _validateAndHashOperation(op);

        address signer = _validateSignatureAndRole(digest, BURNER_ROLE, signature);
        if (signer != burner) {
            revert CannotBurnFromOtherAccounts();
        }

        _useNonce(burner);

        _burn(burner, amount);

        emit TokensBurnt(burner, amount);
    }

    /// @notice Bridge assets from this chain to another chain by burning the tokens in this chain
    /// @dev This function can only be called by a non-paused account with Burner role and a valid signature from the bridging user
    /// @param user The address of the user initiating the bridge
    /// @param amount The amount of tokens to bridge
    /// @param fee The fee taken for performing the bridge
    /// @param destinationChain The chain to bridge to
    /// @param expiration The expiration of the signature
    /// @param signature The signature provided by the user
    function initiateBridge(
        address user,
        uint256 amount,
        uint256 fee,
        uint256 destinationChain,
        uint256 expiration,
        bytes memory signature
    ) external onlyRole(BURNER_ROLE) notPaused(msg.sender) {
        if (expiration <= block.timestamp) revert SignatureExpired();
        if (amount == 0) revert ZeroAmount();
        if (destinationChain == block.chainid) revert SameChain();
        if (!chainsWhitelist[destinationChain]) revert ChainNotSupported();
        if (fee >= amount) revert InvalidFee();

        BridgeOperation memory op = BridgeOperation(
            Operation(OperationType.InitiateBridge, user, amount, expiration, nonces(user)),
            fee,
            block.chainid,
            destinationChain
        );
        bytes32 digest = hash(op);

        address signer = digest.recover(signature);
        if (signer != user) {
            revert CannotBurnFromOtherAccounts();
        }

        _useNonce(user);

        _burn(user, amount);

        emit BridgeInitiated(msg.sender, user, amount, fee, destinationChain);
    }

    /// @notice Finish bridging the assets from other chain to this one
    /// @dev This function can only be called by a non-paused account with Minter role and a valid signature from a non-paused account with witness role
    /// @param user The address of the user initiating the bridge
    /// @param witness The address of the witness account from the attestation service
    /// @param amount The amount of tokens that have been bridged
    /// @param fee The fee taken for performing the bridge
    /// @param originChain The chain to bridge from
    /// @param expiration The expiration of the signature
    /// @param signature The signature provided by the witness
    function finishBridge(
        address user,
        address witness,
        uint256 amount,
        uint256 fee,
        uint256 originChain,
        uint256 expiration,
        bytes memory signature
    ) external onlyRole(MINTER_ROLE) notPaused(msg.sender) notPaused(witness) {
        if (expiration <= block.timestamp) revert SignatureExpired();
        if (amount == 0) revert ZeroAmount();
        if (!chainsWhitelist[originChain]) revert ChainNotSupported();
        if (fee >= amount) revert InvalidFee();

        {
            uint256 minterAmt = _calculateMintLimit(msg.sender, amount);
            uint256 witnessAmt = _calculateMintLimit(witness, amount);

            /* We want bridging to be fast, if the limit for a witness or mechant is reached,
         the backend will relay it to a different merchant or witness.
         But bridging mints should never be queued. */
            if (amount > minterAmt) {
                revert BridgeMinterLimitSurpassed(msg.sender);
            }
            if (amount > witnessAmt) {
                revert BridgeMinterLimitSurpassed(witness);
            }
        }

        BridgeOperation memory op = BridgeOperation(
            Operation(OperationType.FinishBridge, user, amount, expiration, nonces(witness)),
            fee,
            originChain,
            block.chainid
        );
        bytes32 digest = hash(op);

        address signer = digest.recover(signature);
        if (signer != witness) {
            revert SignerIsNotWitness();
        }
        _checkRole(WITNESS_ROLE, witness);

        _useNonce(witness);

        // We already checked the minted amount doesn't surpass the limit.
        lastEpoch[msg.sender].minted += amount.toUint208();
        lastEpoch[witness].minted += amount.toUint208();

        _mint(user, amount - fee);
        _mint(msg.sender, fee);
    }

    /// @notice Execute any mint operation that has been left pending on the queue
    /// @dev This function can only be called by a multisig with Executor role on an operation from a non-paused minter
    /// @param minter The address of the minter account that initiated the operation
    /// @param amount The amount of tokens that are being bridged
    /// @param timestamp The timestamp at which the operation was queued
    /// @param predecessor The preceeding operation in the queue
    function executeQueue(address minter, uint256 amount, uint256 timestamp, bytes32 predecessor)
        external
        onlyRole(EXECUTOR_ROLE)
        notPaused(minter)
    {
        (bytes32 id, OperationState state) = getQueuedOperation(minter, amount, timestamp, predecessor);

        if (state == OperationState.Unset) {
            revert OperationDoesNotExist();
        } else if (state == OperationState.Minted) {
            revert OperationAlreadyMinted();
        } else if (state == OperationState.Expired) {
            revert OperationExpired();
        } else {
            mintQueueState[id] = OperationState.Minted;
            _mint(minter, amount);
        }
    }

    /*
        - ONLY ADMIN EXTERNAL FUNCTIONS -
    */

    /// @notice Set mint limit for a given minter account
    /// @dev This function can only be called by the admin
    /// @param minter The minter account to set the mint limit for
    /// @param amount The amount to set the limit to
    function setMintLimit(address minter, uint256 amount) external onlyRole(DEFAULT_ADMIN_ROLE) {
        _setMintLimit(minter, amount);
    }

    /// @notice Whitelist/Blacklist a chain for bridging
    /// @dev This function can only be called by the admin
    /// @param chain The chain to whitelist
    /// @param whitelist Whether to whitelist or blacklist the chain
    function setChainWhitelist(uint256 chain, bool whitelist) external onlyRole(DEFAULT_ADMIN_ROLE) {
        _setChainWhitelist(chain, whitelist);
    }

    /// @notice Blacklist/Whitelist a user from transfering the tokens.
    /// @dev This function can only be called by the admin, by default all users are whitelisted
    /// @param user The chain to blacklist/whitelist
    /// @param blacklist Whether to blacklist or whitelist the user
    function setUserBlacklist(address user, bool blacklist) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (user == address(0)) revert ZeroAddress();
        userBlacklist[user] = blacklist;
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
        if (!hasRole(MINTER_ROLE, account) && !hasRole(WITNESS_ROLE, account) && !hasRole(BURNER_ROLE, account)) {
            revert InvalidRole();
        }

        lastEpoch[account] = Epoch({startTimestamp: block.timestamp.toUint48(), minted: uint208(0)});
    }

    /*
        - PUBLIC FUNCTIONS -
    */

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
            keccak256(abi.encode(BRIDGE_OPERATION_TYPE_HASH, opHash, op.fee, op.originChain, op.destinationChain))
        );
    }

    function getQueuedOperation(address minter, uint256 amount, uint256 timestamp, bytes32 predecessor)
        public
        view
        returns (bytes32, OperationState)
    {
        bytes32 id = queueId(minter, amount, timestamp, predecessor);

        if (block.timestamp >= timestamp + QUEUE_EXPIRATION) {
            return (id, OperationState.Expired);
        } else {
            return (id, mintQueueState[id]);
        }
    }

    function queueId(address minter, uint256 amount, uint256 timestamp, bytes32 predecessor)
        public
        pure
        returns (bytes32)
    {
        return keccak256(abi.encodePacked(minter, amount, timestamp, predecessor));
    }

    /*
        - INTERNAL FUNCTIONS -
    */

    function _setMintLimit(address minter, uint256 amount) internal {
        if (!hasRole(MINTER_ROLE, minter) && !hasRole(WITNESS_ROLE, minter)) revert InvalidRole();
        mintLimit[minter] = amount;
    }

    function _setChainWhitelist(uint256 chain, bool whitelist) internal {
        chainsWhitelist[chain] = whitelist;
    }

    function getMintedAmountLastEpoch(address account) external view returns (uint256) {
        if ((block.timestamp - lastEpoch[account].startTimestamp) / EPOCH_DURATION != 0) {
            return 0;
        } else {
            return lastEpoch[account].minted;
        }
    }

    function getRemainingMintLimit(address account) external view returns (uint256) {
        uint256 limitAmt = mintLimit[account];
        if ((block.timestamp - lastEpoch[account].startTimestamp) / EPOCH_DURATION != 0) {
            return limitAmt;
        } else {
            uint256 mintedAmt = lastEpoch[account].minted;

            if(limitAmt > mintedAmt) {
                return limitAmt - mintedAmt;
            } else {
                return 0;
            }
        }
    }

    function _calculateMintLimit(address account, uint256 amount) internal returns (uint256) {
        Epoch memory epoch = lastEpoch[account];
        uint256 limitAmt = mintLimit[account];

        if ((block.timestamp - epoch.startTimestamp) / EPOCH_DURATION != 0) {
            if (amount <= limitAmt) {
                // Create new epoch
                lastEpoch[account].startTimestamp = block.timestamp.toUint48();
                lastEpoch[account].minted = 0;

                return amount;
            } else {
                // Create new epoch
                lastEpoch[account].startTimestamp = block.timestamp.toUint48();
                lastEpoch[account].minted = 0;

                return limitAmt;
            }
        } else {
            if (amount + epoch.minted > limitAmt) {
                if (epoch.minted < limitAmt) {
                    return limitAmt - epoch.minted;
                } else {
                    return 0;
                }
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

        // Update the epochs with the amounts
        if (mintedAmt != 0) {
            lastEpoch[minter].minted += mintedAmt.toUint208();
            lastEpoch[witness].minted += mintedAmt.toUint208();
        }

        // If the full amount cannot be minted, queue the remaining.
        if (mintedAmt != amount) {
            /* Queue the remaining amount, the tail of the queue is used as salt to avoid collisions
            even if two mint operations with the same arguments come in the same block.
            */
            bytes32 predecessor = mintQueueTail;
            bytes32 id = queueId(minter, amount - mintedAmt, block.timestamp, predecessor);

            mintQueueState[id] = OperationState.Waiting;
            mintQueueTail = id;

            emit MintQueued(minter, amount, block.timestamp, predecessor);
        }

        return mintedAmt;
    }

    function _update(address from, address to, uint256 value) internal override {
        if (userBlacklist[msg.sender] || userBlacklist[from] || userBlacklist[to]) revert BlacklistedAddress();
        super._update(from, to, value);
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

    function _checkNotPaused(address account) internal view {
        if (paused[account]) revert AccountPaused();
    }
}
