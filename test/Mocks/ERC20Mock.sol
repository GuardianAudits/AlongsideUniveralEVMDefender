// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.20;

import {ERC20, ERC20Permit} from "openzeppelin-contracts/token/ERC20/extensions/ERC20Permit.sol";

contract ERC20Mock is ERC20Permit {
    uint8 public immutable tokenDecimals;

    constructor(string memory name_, string memory symbol_, uint8 _decimals) ERC20(name_, symbol_) ERC20Permit(name_) {
        tokenDecimals = _decimals;
    }

    function mint(address account, uint256 value) external {
        _mint(account, value);
    }

    function decimals() public view override returns (uint8) {
        return tokenDecimals;
    }
}
