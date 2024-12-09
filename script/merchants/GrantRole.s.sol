pragma solidity ^0.8.20;

import {Script} from "forge-std/Script.sol";
import {Environment, UniversalChain, TypesLibrary} from "script/base/Types.sol";
import {MerchantBase} from "src/Merchant/MerchantBase.sol";

contract GrantRole is Script {
    using TypesLibrary for UniversalChain;

    Environment constant ENVIRONMENT = Environment.Production;
    UniversalChain constant CHAIN = UniversalChain.Ethereum;

    MerchantBase constant MERCHANT = MerchantBase(0x77C846c62DC7A04cc108A5D6285Ad4D1259cDF11);

    address constant NEW_ROLE_HOLDER = 0x3F03f469c8CB1EDe015f282a219E84016c850c8B;

    bytes32 constant DEFAULT_ADMIN_ROLE = 0x00;
    bytes32 constant EXECUTOR_ROLE = keccak256("EXECUTOR_ROLE");
    bytes32 constant WITNESS_ROLE = keccak256("WITNESS_ROLE");

    function run() public {
        vm.createSelectFork(vm.rpcUrl(CHAIN.toString()));
        vm.startBroadcast();
        MERCHANT.grantRole(WITNESS_ROLE, NEW_ROLE_HOLDER);
        vm.stopBroadcast();
    }
}