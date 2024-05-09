// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import {Initializable} from "openzeppelin-contracts-upgradeable/contracts/proxy/utils/Initializable.sol";
import {ERC20Upgradeable} from "openzeppelin-contracts-upgradeable/contracts/token/ERC20/ERC20Upgradeable.sol";
import {AccessControlDefaultAdminRulesUpgradeable} from
    "openzeppelin-contracts-upgradeable/contracts/access/extensions/AccessControlDefaultAdminRulesUpgradeable.sol";
import {MessageHashUtils} from "openzeppelin-contracts/contracts/utils/cryptography/MessageHashUtils.sol";
import {ECDSA} from "openzeppelin-contracts/contracts/utils/cryptography/ECDSA.sol";

contract WrappedAsset is Initializable, AccessControlDefaultAdminRulesUpgradeable, ERC20Upgradeable {
    using MessageHashUtils for bytes32;
    using ECDSA for bytes32;

    event TokensBurnt(address indexed burner, uint256 amount);

    error SignatureExpired();
    error ZeroAmount();
    error CannotMintFromOtherAccounts();
    error CannotBurnOtherAccounts();
    error OperationNotWaiting();
    error MintLimitReached();

    uint256 internal constant EPOCH_DURATION = 1 days;
    uint256 internal constant QUEUE_EXPIRATION = 3 days;
    uint48 internal constant ADMIN_TRANSFER_DELAY = 1 days;

    bytes32 public constant MINTER_ROLE = keccak256("MINTER_ROLE");
    bytes32 public constant BURNER_ROLE = keccak256("BURNER_ROLE");
    bytes32 public constant CONTROLLER_ROLE = keccak256("CONTROLLER_ROLE");
    bytes32 public constant EXECUTOR_ROLE = keccak256("EXECUTOR_ROLE");

    bytes32 public constant MINT_TYPEHASH = keccak256("MINT_TYPEHASH");
    bytes32 public constant BURN_TYPEHASH = keccak256("BURN_TYPEHASH");

    enum OperationState {
        Unset,
        Waiting,
        Minted,
        Expired
    }

    // TODO: totalMinted doesn't include 2-step mints, may rename it.
    struct Epoch {
        uint16 index;
        uint48 startTimestamp;
        uint192 totalMinted;
    }

    mapping(address => Epoch) public lastEpoch;
    mapping(bytes32 => OperationState) public mintQueue;
    mapping(address => uint256) public mintLimit;
    mapping(address => uint256) public nonces;

    constructor() {
        _disableInitializers();
    }

    function initialize(string memory name_, string memory symbol_, address owner_) external initializer {
        __AccessControlDefaultAdminRules_init(ADMIN_TRANSFER_DELAY, owner_);
        __ERC20_init(name_, symbol_);
    }

    function mint(uint256 amount, uint256 expiration, bytes memory controlSig)
        external
        onlyRole(MINTER_ROLE)
        returns (uint256)
    {
        bytes32 messageHash = _validateHash(MINT_TYPEHASH, msg.sender, amount, expiration);

        return _mint(messageHash, msg.sender, amount, controlSig);
    }

    function mint(address minter, uint256 amount, uint256 expiration, bytes memory minterSig, bytes memory controlSig)
        external
        returns (uint256)
    {
        bytes32 messageHash = _validateHash(MINT_TYPEHASH, msg.sender, amount, expiration);

        address signerMint = _validateSignature(messageHash, MINTER_ROLE, minterSig);
        if (signerMint != minter) {
            revert CannotMintFromOtherAccounts();
        }

        nonces[minter]++;

        return _mint(messageHash, minter, amount, controlSig);
    }

    function burn(uint256 amount) external onlyRole(BURNER_ROLE) {
        _burn(msg.sender, amount);
    }

    function burn(address burner, uint256 amount, uint256 expiration, bytes memory signature) external {
        if (expiration < block.timestamp) revert SignatureExpired();
        if (amount == 0) revert ZeroAmount();

        bytes32 messageHash = hashSig(BURN_TYPEHASH, burner, amount, expiration);

        address signer = _validateSignature(messageHash, BURNER_ROLE, signature);
        if (signer != burner) {
            revert CannotBurnOtherAccounts();
        }

        nonces[burner]++;

        _burn(burner, amount);

        emit TokensBurnt(burner, amount);
    }

    function executeQueue(address minter, uint256 amount, uint256 timestamp) external onlyRole(EXECUTOR_ROLE) {
        bytes32 id = hashQueue(minter, amount, timestamp);

        if (mintQueue[id] != OperationState.Waiting) {
            revert OperationNotWaiting();
        }

        if (block.timestamp > timestamp + QUEUE_EXPIRATION) {
            mintQueue[id] = OperationState.Expired;
        }

        mintQueue[id] = OperationState.Minted;
        _mint(minter, amount);
    }

    function hashSig(bytes32 typehash, address signer, uint256 amount, uint256 expiration)
        public
        view
        returns (bytes32)
    {
        return keccak256(
            abi.encodePacked(typehash, signer, nonces[signer], amount, expiration, block.chainid, address(this))
        ).toEthSignedMessageHash();
    }

    function hashQueue(address minter, uint256 amount, uint256 timestamp) public pure returns (bytes32) {
        return keccak256(abi.encode(minter, amount, timestamp));
    }

    function _validateSignature(bytes32 messageHash, bytes32 role, bytes memory signature)
        internal
        returns (address signer)
    {
        signer = messageHash.recover(signature);
        _checkRole(role, signer);
    }

    function _validateHash(bytes32 typehash, address minter, uint256 amount, uint256 expiration)
        internal
        returns (bytes32)
    {
        if (expiration < block.timestamp) revert SignatureExpired();
        if (amount == 0) revert ZeroAmount();

        return hashSig(typehash, minter, amount, expiration);
    }

    function _calculateMintLimit(address account, uint256 amount) internal returns (uint256) {
        Epoch memory epoch = lastEpoch[account];
        uint256 limitAmt = mintLimit[account];

        if (amount > limitAmt) revert MintLimitReached();

        if ((block.timestamp - epoch.startTimestamp) % EPOCH_DURATION != 0) {
            // Create new epoch
            lastEpoch[account].index = epoch.index + 1;
            lastEpoch[account].startTimestamp = uint48(block.timestamp);
            lastEpoch[account].totalMinted = uint192(amount);

            return amount;
        } else {
            if (amount + epoch.totalMinted < limitAmt) {
                return limitAmt - epoch.totalMinted;
            } else {
                return amount;
            }
        }
    }

    function _mint(bytes32 messageHash, address minter, uint256 amount, bytes memory controlSig)
        internal
        returns (uint256)
    {
        address signerCtl = _validateSignature(messageHash, CONTROLLER_ROLE, controlSig);

        nonces[signerCtl]++;

        uint256 minterAmt = _calculateMintLimit(minter, amount);
        uint256 ctlAmt = _calculateMintLimit(signerCtl, amount);

        // Mint the lowest amount of both.
        uint256 mintedAmt = minterAmt < ctlAmt ? minterAmt : ctlAmt;
        _mint(minter, mintedAmt);

        // Queue the remaining amount
        bytes32 queueId = hashQueue(minter, amount - mintedAmt, block.timestamp);
        mintQueue[queueId] = OperationState.Waiting;

        return mintedAmt;
    }
}
