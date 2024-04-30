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

    error SignatureUsed();
    error SignatureExpired();
    error ZeroAmount();
    error CannotBurnOtherAccounts();

    uint48 internal constant ADMIN_TRANSFER_DELAY = 1 days;

    bytes32 public constant MINTER_ROLE = keccak256("MINTER_ROLE");
    bytes32 public constant BURNER_ROLE = keccak256("BURNER_ROLE");

    bytes32 public constant MINT_TYPEHASH = keccak256("MINT_TYPEHASH");
    bytes32 public constant BURN_TYPEHASH = keccak256("BURN_TYPEHASH");

    mapping(bytes32 => bool) public usedSigns;

    constructor() {
        _disableInitializers();
    }

    function initialize(string memory name_, string memory symbol_, address owner_) external initializer {
        __AccessControlDefaultAdminRules_init(ADMIN_TRANSFER_DELAY, owner_);
        __ERC20_init(name_, symbol_);
    }

    function mint(address account_, uint256 value_) external onlyRole(MINTER_ROLE) {
        _mint(account_, value_);
    }

    function mint(address account_, uint256 value_, uint256 expiration, bytes memory signature) external {
        bytes32 messageHash = _checkMessage(MINT_TYPEHASH, account_, value_, expiration);
        _useSign(messageHash, MINTER_ROLE, signature);
        _mint(account_, value_);
    }

    function burn(uint256 value_) external onlyRole(BURNER_ROLE) {
        _burn(msg.sender, value_);
    }

    function burn(address account_, uint256 value_, uint256 expiration, bytes memory signature) external {
        bytes32 messageHash = _checkMessage(BURN_TYPEHASH, account_, value_, expiration);
        if (_useSign(messageHash, BURNER_ROLE, signature) != account_) revert CannotBurnOtherAccounts();
        _burn(account_, value_);
    }

    function computeHash(bytes32 typehash, address account, uint256 value, uint256 expiration)
        public
        view
        returns (bytes32)
    {
        return keccak256(abi.encodePacked(typehash, account, value, expiration, block.chainid, address(this)))
            .toEthSignedMessageHash();
    }

    function _checkMessage(bytes32 typehash, address account, uint256 value, uint256 expiration)
        internal
        view
        returns (bytes32 messageHash)
    {
        if (expiration < block.timestamp) revert SignatureExpired();
        if (value == 0) revert ZeroAmount();

        messageHash = computeHash(typehash, account, value, expiration);

        if (usedSigns[messageHash]) revert SignatureUsed();
    }

    function _useSign(bytes32 messageHash, bytes32 role, bytes memory signature) internal returns (address signer) {
        signer = messageHash.recover(signature);
        _checkRole(role, signer);

        usedSigns[messageHash] = true;
    }
}
