// SPDX-License-Identifier: MIT
pragma solidity ^0.8.26;

import {MockERC20} from "solmate/src/test/utils/mocks/MockERC20.sol";
import {IMinimalWrappedAssetV2} from "src/v4-hook/interfaces/IMinimalWrappedAssetV2.sol";

/// @notice ERC20 test mock that also exposes the minimal wrapped asset blacklist API.
contract BlacklistWrappedAssetMock is MockERC20, IMinimalWrappedAssetV2 {
    mapping(address => bool) private _blacklist;

    constructor(string memory name_, string memory symbol_, uint8 decimals_) MockERC20(name_, symbol_, decimals_) {}

    function setUserBlacklist(address user, bool status) external {
        _blacklist[user] = status;
    }

    function getUserBlacklist(address user) external view override returns (bool) {
        return _blacklist[user];
    }
}
