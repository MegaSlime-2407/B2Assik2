// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

/// @notice Test token A for the AMM pair (open mint for test environments).
contract TokenA is ERC20 {
    constructor() ERC20("Token A", "TKA") {}

    function mint(address to, uint256 amount) external {
        _mint(to, amount);
    }
}
