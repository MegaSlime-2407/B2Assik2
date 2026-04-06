// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {Test} from "forge-std/Test.sol";
import {StdInvariant} from "forge-std/StdInvariant.sol";
import {SimpleERC20} from "../src/SimpleERC20.sol";

contract SimpleERC20Test is Test {
    SimpleERC20 internal token;

    address internal alice = address(0xA11CE);
    address internal bob = address(0xB0B);

    function setUp() public {
        token = new SimpleERC20("Course Token", "CRS");
        token.mint(alice, 1_000 ether);
        token.mint(bob, 500 ether);
    }

    function test_MintIncreasesBalanceAndTotalSupply() public {
        token.mint(alice, 100 ether);
        assertEq(token.balanceOf(alice), 1_100 ether);
        assertEq(token.totalSupply(), 1_600 ether);
    }

    function test_RevertMintNotOwner() public {
        vm.prank(bob);
        vm.expectRevert(bytes("SimpleERC20: not owner"));
        token.mint(bob, 1);
    }

    function test_TransferMovesBalance() public {
        vm.prank(alice);
        token.transfer(bob, 200 ether);
        assertEq(token.balanceOf(alice), 800 ether);
        assertEq(token.balanceOf(bob), 700 ether);
    }

    function test_RevertTransferInsufficientBalance() public {
        vm.prank(alice);
        vm.expectRevert();
        token.transfer(bob, 10_000 ether);
    }

    function test_TransferToZeroReverts() public {
        vm.prank(alice);
        vm.expectRevert();
        token.transfer(address(0), 1 ether);
    }

    function test_ApproveAndTransferFrom() public {
        vm.prank(alice);
        token.approve(bob, 300 ether);
        assertEq(token.allowance(alice, bob), 300 ether);

        vm.prank(bob);
        token.transferFrom(alice, bob, 100 ether);
        assertEq(token.balanceOf(bob), 600 ether);
        assertEq(token.allowance(alice, bob), 200 ether);
    }

    function test_RevertTransferFromInsufficientAllowance() public {
        vm.prank(alice);
        token.approve(bob, 10 ether);
        vm.prank(bob);
        vm.expectRevert();
        token.transferFrom(alice, bob, 20 ether);
    }

    function test_TransferFromDecreasesAllowance() public {
        vm.prank(alice);
        token.approve(bob, 100 ether);
        vm.prank(bob);
        token.transferFrom(alice, bob, 40 ether);
        assertEq(token.allowance(alice, bob), 60 ether);
    }

    function test_TransferZeroAmount() public {
        vm.prank(alice);
        token.transfer(bob, 0);
        assertEq(token.balanceOf(alice), 1_000 ether);
    }

    function test_Metadata() public view {
        assertEq(token.name(), "Course Token");
        assertEq(token.symbol(), "CRS");
        assertEq(token.decimals(), 18);
    }

    function testFuzz_Transfer(address to, uint256 amount) public {
        vm.assume(to != address(0));
        vm.assume(to != alice);
        amount = bound(amount, 0, token.balanceOf(alice));

        vm.prank(alice);
        token.transfer(to, amount);

        assertEq(token.balanceOf(alice), 1_000 ether - amount);
        assertEq(token.totalSupply(), 1_500 ether);
    }
}

/// @dev Handler for invariant runs: only transfers among pre-funded holders.
contract ERC20TransferHandler is Test {
    SimpleERC20 public token;
    address[] internal _holders;
    uint256 public supplySnapshot;

    constructor(SimpleERC20 t, address[] memory holders_) {
        token = t;
        for (uint256 i = 0; i < holders_.length; i++) {
            _holders.push(holders_[i]);
        }
        supplySnapshot = t.totalSupply();
    }

    function holdersLength() external view returns (uint256) {
        return _holders.length;
    }

    function holder(uint256 i) external view returns (address) {
        return _holders[i];
    }

    function transfer(uint256 fromIdx, uint256 toIdx, uint256 rawAmount) external {
        uint256 n = _holders.length;
        fromIdx = fromIdx % n;
        toIdx = toIdx % n;
        address from = _holders[fromIdx];
        address to = _holders[toIdx];
        uint256 bal = token.balanceOf(from);
        uint256 amt = bal == 0 ? 0 : rawAmount % (bal + 1);
        vm.prank(from);
        token.transfer(to, amt);
    }
}

contract SimpleERC20InvariantTest is StdInvariant, Test {
    SimpleERC20 internal token;
    ERC20TransferHandler internal handler;

    function setUp() public {
        token = new SimpleERC20("Inv Token", "INV");
        address a = address(0x101);
        address b = address(0x102);
        address c = address(0x103);
        token.mint(a, 1_000 ether);
        token.mint(b, 1_000 ether);
        token.mint(c, 1_000 ether);

        address[] memory hs = new address[](3);
        hs[0] = a;
        hs[1] = b;
        hs[2] = c;
        handler = new ERC20TransferHandler(token, hs);
        targetContract(address(handler));
    }

    function invariant_totalSupplyUnchangedByTransfers() public view {
        assertEq(token.totalSupply(), handler.supplySnapshot());
    }

    function invariant_noBalanceExceedsTotalSupply() public view {
        uint256 ts = token.totalSupply();
        assertLe(token.balanceOf(handler.holder(0)), ts);
        assertLe(token.balanceOf(handler.holder(1)), ts);
        assertLe(token.balanceOf(handler.holder(2)), ts);
    }
}
