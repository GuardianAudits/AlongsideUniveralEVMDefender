pragma solidity ^0.8.20;

import {Script, console} from "forge-std/Script.sol";
import {GnosisTest, GnosisTransaction} from "test/Helpers/GnosisTest.sol";

import {Environment, UniversalChain, TypesLibrary} from "script/base/Types.sol";
import {MerchantL2} from "src/Merchant/MerchantL2.sol";

contract SetReactor is Script {
    using TypesLibrary for UniversalChain;

    Environment constant ENVIRONMENT = Environment.Production;
    UniversalChain constant CHAIN = UniversalChain.Ethereum;

    MerchantL2 constant MERCHANT = MerchantL2(0x77C846c62DC7A04cc108A5D6285Ad4D1259cDF11);

    address constant MULTISIG = 0x74eD5ED72Df3BFF374e4C87B8ff4bdEbCA954Abe;
    address constant NEW_REACTOR = 0xC5DC4B297F4e90A84d3b229523fd9d0247CF470f;
    address constant NEW_CONTROLLER = 0x09485A0a7Cf3A0087cB87Cfa45e600702Dcff3dd;
    address constant NEW_CB_DEPOSIT = 0xcA2c08d326D9C6Fd7cf9c8bc419aEd1A3C3B008b;

    function run() public {
        vm.createSelectFork(vm.rpcUrl(CHAIN.toString()));

        GnosisTransaction[] memory batch = new GnosisTransaction[](1);
        batch[0] = GnosisTransaction({
            to: address(MERCHANT),
            data: abi.encodeWithSelector(MerchantL2.setReactor.selector, NEW_REACTOR)
        });
        batch[1] = GnosisTransaction({
            to: address(MERCHANT),
            data: abi.encodeWithSelector(MerchantL2.setController.selector, NEW_CONTROLLER)
        });

        // Prepare calldata for upgrading the beacon
        GnosisTest gnosis = new GnosisTest(MULTISIG);

        bytes memory batchExecutionData = gnosis.getBatchExecutionData(batch);


        console.log("Multisig execution data:");
        console.logBytes(batchExecutionData);
    }
}