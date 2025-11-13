// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {IMerchantController} from "src/interfaces/IMerchantController.sol";
import {MockERC20} from "solmate/src/test/utils/mocks/MockERC20.sol";

contract MockMerchantController is IMerchantController {
    // Track per-asset mint and burn totals for assertions in tests
    mapping(address => uint256) public minted;
    mapping(address => uint256) public burned;

    event Minted(address indexed uAsset, uint256 amount);
    event Burned(address indexed uAsset, uint256 amount);

    function mint(address uAsset, address to, uint256 amount) external override {
        minted[uAsset] += amount;
        MockERC20(uAsset).mint(to, amount);
        emit Minted(uAsset, amount);
    }

    function burn(address uAsset, address from, uint256 amount) external override {
        burned[uAsset] += amount;
        MockERC20(uAsset).burn(from, amount);
        emit Burned(uAsset, amount);
    }

    function isAssetWhitelisted(address asset) external view override returns (bool) {
        return true;
    }
}
