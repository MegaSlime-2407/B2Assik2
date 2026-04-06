// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Script, console2} from "forge-std/Script.sol";
import {TokenA} from "../src/TokenA.sol";
import {TokenB} from "../src/TokenB.sol";
import {AMM} from "../src/AMM.sol";
import {SimpleERC20} from "../src/SimpleERC20.sol";
import {LendingPool} from "../src/LendingPool.sol";

contract DeployScript is Script {
    function run() external {
        uint256 pk = vm.envUint("PRIVATE_KEY");
        vm.startBroadcast(pk);

        SimpleERC20 course = new SimpleERC20("Course ERC20", "CRS");
        TokenA a = new TokenA();
        TokenB b = new TokenB();
        (address t0, address t1) = address(a) < address(b) ? (address(a), address(b)) : (address(b), address(a));
        AMM amm = new AMM(t0, t1);
        LendingPool pool = new LendingPool(a, b, 5e16, 10e16);

        console2.log("SimpleERC20", address(course));
        console2.log("TokenA", address(a));
        console2.log("TokenB", address(b));
        console2.log("AMM", address(amm));
        console2.log("LendingPool", address(pool));

        vm.stopBroadcast();
    }
}
