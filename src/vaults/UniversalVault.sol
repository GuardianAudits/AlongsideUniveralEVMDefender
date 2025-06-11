// SPDX-License-Identifier: MIT
pragma solidity ^0.8.30;

import {ERC20Upgradeable, IERC20} from "@openzeppelin/contracts-upgradeable/token/ERC20/ERC20Upgradeable.sol";
import {ERC20Permit} from "@openzeppelin/contracts/token/ERC20/extensions/ERC20Permit.sol";
import {SafeERC20} from "@openzeppelin/contracts/token/ERC20/utils/SafeERC20.sol";

contract UniversalVault is ERC20Upgradeable, ERC20Permit {
    using SafeERC20 for IERC20;

    event Deposit(address indexed receiver, address caller, uint256 assets, uint256 shares);

    IERC20 public stakingToken;

    uint256 public remainingStakingLimit;


    constructor() {
        _disableInitializers();
    }

    function intialize() external Initializable {

    }

    function deposit(uint256 assets, address receiver) public virtual returns (uint256) {
        // TODO: add a staking limit



        uint256 shares = previewDeposit(assets);
        _deposit(_msgSender(), receiver, assets, shares);

        return shares;
    }

    function previewDeposit(uint256 assets) public virtual returns (uint256) {
        return assets;
    }

    function _convertToShares(uint256 assets) internal virtual returns (uint256) {
        return assets;
    }
    
    function _deposit(address caller, address receiver, uint256 assets, uint256 shares) internal virtual {
        // TODO: should we transfer to the manager directly or to the vault?
        stakingToken.safeTransferFrom(caller, address(this), assets);
        _mint(receiver, shares);

        emit Deposit(receiver, caller, assets, shares);
    }
}
