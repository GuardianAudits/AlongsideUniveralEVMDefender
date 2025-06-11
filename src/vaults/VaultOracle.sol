// SPDX-License-Identifier: MIT
pragma solidity ^0.8.0;

import {AccessControlUpgradeable} from "@openzeppelin/contracts-upgradeable/access/AccessControlUpgradeable.sol";

contract VaultOracle is AccessControlUpgradeable {
    error MaxPriceChangeExceeded();
    error UpdateIntervalTooShort();

    bytes32 public constant ORACLE_UPDATER_ROLE = keccak256("ORACLE_UPDATER_ROLE");
    bytes32 public constant ORACLE_SIGNER_ROLE = keccak256("ORACLE_SIGNER_ROLE");

    uint256 public constant MIN_UPDATE_INTERVAL = 1 hours;
    uint256 public constant MAX_PRICE_CHANGE = 2e15; // 20 bps

    struct Vault {
        uint128 epoch;
        uint128 lastUpdated;
    }

    mapping(address => Vault) public vaults;
    // Vault => Epoch => Price
    mapping(address => mapping(uint256 => uint256)) public prices;

    function initialize(address[] memory vaults) external Initializable {
        _grantRole(DEFAULT_ADMIN_ROLE, _msgSender());

        uint256 length = vaults.length;
        for (uint256 i = 0; i < length; i++) {
            vaults[vaults[i]] = Vault({epoch: 0, lastUpdated: block.timestamp});
        }
    }

    // TODO: should we seggregate signers per vault also?
    function updatePrice

    function _updatePrice(address vaultAddr, uint256 newPrice) internal {
        Vault memory vault = vaults[vaultAddr];
        uint256 lastPrice = prices[vaultAddr][vault.epoch];

        _checkUpdateInterval(vault.lastUpdated);
        _checkPriceChange(lastPrice, newPrice);

        // Update the price for the current epoch
        prices[vaultAddr][vault.epoch] = newPrice;

        // Move to a new epoch
        vaults[vaultAddr].epoch++;
        vaults[vaultAddr].lastUpdated = block.timestamp;
    }

    function _checkUpdateInterval(uint256 lastUpdated) internal view {
        if (block.timestamp - lastUpdated < MIN_UPDATE_INTERVAL) {
            revert UpdateIntervalTooShort();
        }
    }

    function _checkPriceChange(uint256 lastPrice, uint256 newPrice) internal pure {
        uint256 maxDiff = (lastPrice * MAX_PRICE_CHANGE) / 1e18;
        if (newPrice > lastPrice + maxDiff || newPrice < lastPrice - maxDiff) {
            revert MaxPriceChangeExceeded();
        }
    }
}