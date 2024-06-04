// SPDX-License-Identifier: UNLICENSED
pragma solidity ^0.8.0;

import "script/BaseScript.sol";

import {IPermit2} from "permit2/src/interfaces/IPermit2.sol";
import {ExclusiveDutchOrderReactor} from "UniswapX/src/reactors/ExclusiveDutchOrderReactor.sol";
import {OrderQuoter} from "UniswapX/src/lens/OrderQuoter.sol";

contract DeployAggregatorScript is BaseScript {
    function run(address permit2, address multisig) public returns (address reactorAddr, address quoterAddr) {
        bytes32 reactorSalt = keccak256(abi.encodePacked("Universal Staging ExlcusiveDutchOrderReactor", deploySalt));
        bytes32 quoterSalt = keccak256(abi.encodePacked("Universal Staging Quoter", deploySalt));
        vm.startBroadcast(deployerKey);

        ExclusiveDutchOrderReactor reactor =
            new ExclusiveDutchOrderReactor{salt: reactorSalt}(IPermit2(permit2), multisig);
        OrderQuoter quoter = new OrderQuoter{salt: quoterSalt}();

        vm.stopBroadcast();

        reactorAddr = address(reactor);
        quoterAddr = address(quoter);

        console2.log("Reactor: ", reactorAddr);
        console2.log("Quoter: ", quoterAddr);
    }
}
