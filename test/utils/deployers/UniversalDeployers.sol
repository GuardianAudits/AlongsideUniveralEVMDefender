import {Test} from "forge-std/Test.sol";

import {UniversalOracle} from "src/Oracle/UniversalOracle_new.sol";
import {MockMerchantController} from "../mocks/MockMerchantController.sol";

import {IJITOracle} from "src/Oracle/IJITOracle.sol";
import {IMerchantController} from "src/interfaces/IMerchantController.sol";

contract UniversalDeployers is Test {
    address public immutable ORACLE_REPORTER_ADDRESS;

    IJITOracle universalOracle;
    IMerchantController merchantController;

    constructor() {
        ORACLE_REPORTER_ADDRESS = makeAddr("ORACLE_REPORTER");
    }

    function deployUniversalOracle() internal {
        UniversalOracle oracle = new UniversalOracle();
        universalOracle = IJITOracle(address(oracle));

        oracle.grantRole(oracle.ORACLE_REPORTER_ROLE(), ORACLE_REPORTER_ADDRESS);
    }

    function deployMerchantController() internal {
        merchantController = IMerchantController(address(new MockMerchantController()));
    }
}
