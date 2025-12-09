// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import {FixedPointMathLib} from "solady/utils/FixedPointMathLib.sol";
import {SafeCastLib} from "solady/utils/SafeCastLib.sol";

import {AccessControlDefaultAdminRules} from "openzeppelin-contracts/access/extensions/AccessControlDefaultAdminRules.sol";

abstract contract MintLimiter is AccessControlDefaultAdminRules {
    struct Epoch {
        uint48 startTimestamp;
        int104 minted;
    }

    // Note: both mint limit and minted should be denominated in 8 decimals precision
    struct Actor {
        uint104 mintLimit;
        Epoch epoch;
    }

    bytes32 public constant MINT_LIMIT_ORACLE_UPDATER_ROLE = keccak256("MINT_LIMIT_ORACLE_UPDATER_ROLE");
    bytes32 public constant PAUSER_ROLE = keccak256("PAUSER_ROLE");

    uint256 public constant EPOCH_DURATION = 8 hours;

    // Note: this also is used to check if the asset is whitelisted, price of 0 means the asset is not whitelisted
    mapping(address => uint256) internal assetPrices;
    mapping(address => Actor) internal actors;

    event MintLimitSet(address indexed minter, uint256 limit);

    error ArrayLengthMismatch();
    error AssetNotWhitelisted();
    error InvalidPrice();
    error MintLimitReached(uint256 limitValue, int256 mintValue);
    error InvalidMintValue(uint256 amount, uint256 price);
    error ZeroAddress();
    error ZeroMintLimit();

    constructor(uint48 adminTransferDelay, address multisig) AccessControlDefaultAdminRules(adminTransferDelay, multisig) {
    }

    /* ==============================
     *   External permissioned functions
     * ============================== */
    function setActorMintLimit(address account, uint104 mintLimit) external onlyRole(DEFAULT_ADMIN_ROLE) {
        _setActorMintLimit(account, mintLimit);
    }

    function setMintLimitPrices(address[] memory assets, uint256[] memory prices) external onlyRole(MINT_LIMIT_ORACLE_UPDATER_ROLE) {
        _setMintLimitPrices(assets, prices);
    }

    function setMintLimitPrice(address asset, uint256 price) external onlyRole(MINT_LIMIT_ORACLE_UPDATER_ROLE) {
        _setMintLimitPrice(asset, price);
    }

    function pauseAsset(address asset) external onlyRole(PAUSER_ROLE) {
        assetPrices[asset] = 0;
    }

    function pauseActor(address account) external onlyRole(PAUSER_ROLE) {
        actors[account].mintLimit = 0;
    }


    /* ==============================
     *   External view functions
     * ============================== */

    function getRemainingMintLimit(address account) external view returns (int256) {
        Actor memory actor = actors[account];
        int104 mintLimit = SafeCastLib.toInt104(actor.mintLimit);

        if ((block.timestamp - actor.epoch.startTimestamp) / EPOCH_DURATION != 0) {
            return mintLimit;
        } else {
            if (mintLimit > actor.epoch.minted) {
                return mintLimit - actor.epoch.minted;
            } else {
                return 0;
            }
        }
    }

    function getMintedAmountLastEpoch(address account) external view returns (int256) {
        if ((block.timestamp - actors[account].epoch.startTimestamp) / EPOCH_DURATION != 0) {
            return 0;
        } else {
            return actors[account].epoch.minted;
        }
    }

    /* ==============================
     *   External view functions
     * ============================== */

    function getMintLimitPrice(address asset) external view returns (uint256){
        return assetPrices[asset];
    }

    /* ==============================
     *   Public view functions
     * ============================== */

    function calculateMintValue(address asset, uint256 amount) public view returns (uint104) {
        uint256 price = assetPrices[asset];
        if(price == 0) revert AssetNotWhitelisted();

        uint104 value = SafeCastLib.toUint104(FixedPointMathLib.mulWad(amount, price));
        if(value == 0) revert InvalidMintValue(amount, price);
        return value;
    }


    /* ==============================
     *   Internal functions
     * ============================== */

    function _setActorMintLimit(address account, uint104 mintLimit) internal {
        if(mintLimit == 0) revert ZeroMintLimit();

        actors[account].mintLimit = mintLimit;
    }

    function _setMintLimitPrices(address[] memory assets, uint256[] memory prices) internal {
        uint256 length = assets.length;
        if (length != prices.length) revert ArrayLengthMismatch();

        for (uint256 i; i < length; i++) {
            _setMintLimitPrice(assets[i], prices[i]);
        }
    }

    function _setMintLimitPrice(address asset, uint256 price) internal {
        if (asset == address(0)) revert ZeroAddress();
        if (price == 0) revert InvalidPrice();

        assetPrices[asset] = price;
    }

    function _increaseMintValue(address account, uint104 usdValue) internal {
        Actor memory actor = actors[account];
        int104 usdValueInt = SafeCastLib.toInt104(usdValue);
        int104 mintLimitInt = SafeCastLib.toInt104(actor.mintLimit);

        // If the epoch is over, reset it
        if ((block.timestamp - actor.epoch.startTimestamp) / EPOCH_DURATION != 0) {
            if(usdValueInt > mintLimitInt) {
                revert MintLimitReached(actor.mintLimit, usdValueInt);
            }

            // Create new epoch
            actor.epoch.startTimestamp = SafeCastLib.toUint48(block.timestamp);
            actor.epoch.minted = usdValueInt;
        } else {
            // If there is an existing epoch
            // Check if the value to mint + the minted value is greater than the limit
            int104 newMinted = actor.epoch.minted + usdValueInt;
            if(newMinted > mintLimitInt) {
                revert MintLimitReached(actor.mintLimit, newMinted);
            }

            actor.epoch.minted = newMinted;
        }

        actors[account] = actor;
    }

    function _decreaseMintValue(address account, uint104 usdValue) internal {
        Actor memory actor = actors[account];
        int104 usdValueInt = SafeCastLib.toInt104(usdValue);

        // If the epoch is over, reset it and start with a negative balance (burn credit).
        if ((block.timestamp - actor.epoch.startTimestamp) / EPOCH_DURATION != 0) {
            actor.epoch.startTimestamp = SafeCastLib.toUint48(block.timestamp);
            actor.epoch.minted = -usdValueInt;
        } else {
            actor.epoch.minted = actor.epoch.minted - usdValueInt;
        }

        actors[account] = actor;
    }
    
    function _isAssetWhitelisted(address asset) internal view returns (bool) {
        return assetPrices[asset] != 0;
    }

    function _isAssetActiveForActor(address asset, address account) internal view returns (bool) {
        return assetPrices[asset] != 0 && actors[account].mintLimit != 0;
    }
}
