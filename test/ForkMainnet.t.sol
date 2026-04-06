// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";

interface IERC20Metadata {
    function totalSupply() external view returns (uint256);
    function balanceOf(address) external view returns (uint256);
}

interface IUniswapV2Router02 {
    function WETH() external pure returns (address);
    function swapExactETHForTokens(uint256 amountOutMin, address[] calldata path, address to, uint256 deadline)
        external
        payable
        returns (uint256[] memory amounts);
}

/// @notice Fork tests against Ethereum mainnet. Set `MAINNET_RPC_URL` to a working endpoint to run (otherwise skipped).
contract ForkMainnetTest is Test {
    address internal constant USDC = 0xA0b86991c6218b36c1d19D4a2e9Eb0cE3606eB48;
    address internal constant UNISWAP_V2_ROUTER = 0x7a250d5630B4cF539739dF2C5dAcb4c659F2488D;

    uint256 internal forkId;
    bool internal forkActive;

    function setUp() public {
        string memory rpc = vm.envOr("MAINNET_RPC_URL", string(""));
        if (bytes(rpc).length == 0) {
            forkActive = false;
            return;
        }
        (bool ok,) = address(this).call(abi.encodeCall(this._initFork, (rpc)));
        forkActive = ok;
    }

    /// @dev External so `setUp` can low-level call and ignore RPC failures.
    function _initFork(string calldata rpc) external {
        require(msg.sender == address(this));
        forkId = vm.createFork(rpc, 19_000_000);
        vm.selectFork(forkId);
    }

    function test_ReadUSDCTotalSupplyOnFork() public {
        vm.skip(!forkActive);
        uint256 supply = IERC20Metadata(USDC).totalSupply();
        assertGt(supply, 1e9 * 1e6);
    }

    function test_UniswapV2SwapETHForUSDC() public {
        vm.skip(!forkActive);
        IUniswapV2Router02 router = IUniswapV2Router02(UNISWAP_V2_ROUTER);
        address weth = router.WETH();

        address trader = address(0xCAFE);
        vm.deal(trader, 50 ether);
        uint256 beforeUsdc = IERC20Metadata(USDC).balanceOf(trader);

        address[] memory path = new address[](2);
        path[0] = weth;
        path[1] = USDC;

        vm.prank(trader);
        router.swapExactETHForTokens{value: 1 ether}(1, path, trader, block.timestamp + 600);

        uint256 afterUsdc = IERC20Metadata(USDC).balanceOf(trader);
        assertGt(afterUsdc, beforeUsdc);
    }

    /// @dev `rollFork` advances the forked chain's block number and refreshes blockhash/timestamp.
    function test_RollForkAdvancesBlock() public {
        vm.skip(!forkActive);
        uint256 bn = block.number;
        vm.rollFork(bn + 10);
        assertEq(block.number, bn + 10);
    }
}
