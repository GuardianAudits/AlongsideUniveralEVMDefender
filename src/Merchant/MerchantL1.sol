pragma solidity ^0.8.20;

import {MerchantBase} from "./MerchantBase.sol";

contract MerchantL1 is MerchantBase {
    address public cbDeposit;

    constructor(address _localUsdc, address _socketGateway, uint32 bungeeAcrossRoute)
        MerchantBase(_localUsdc, _socketGateway, bungeeAcrossRoute)
    {}

    function initialize(
        address admin,
        address[] memory actors,
        bytes32[] memory roles,
        uint256[] memory chainIds,
        address[] memory destinations,
        address[] memory usdc
    ) external initializer {
        __MerchantBase_init(admin, actors, roles, chainIds, destinations, usdc);
    }

    function depositUsdc(uint256 amount) external onlyRole(EXECUTOR_ROLE) {
        localUsdc.transfer(cbDeposit, amount);
    }

    function setCbDeposit(address _cbDeposit) external onlyRole(DEFAULT_ADMIN_ROLE) {
        if (_cbDeposit == address(0)) revert ZeroAddress();
        cbDeposit = _cbDeposit;
    }
}
