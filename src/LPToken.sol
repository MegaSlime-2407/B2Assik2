// SPDX-License-Identifier: MIT
pragma solidity ^0.8.20;

import {ERC20} from "@openzeppelin/contracts/token/ERC20/ERC20.sol";

/// @notice LP token mintable only by the AMM; burned from AMM balance after pull.
contract LPToken is ERC20 {
    address public immutable amm;

    error LPTokenOnlyAMM();

    constructor(address amm_, string memory name_, string memory symbol_) ERC20(name_, symbol_) {
        amm = amm_;
    }

    function mint(address to, uint256 amount) external {
        if (msg.sender != amm) revert LPTokenOnlyAMM();
        _mint(to, amount);
    }

    /// @dev AMM pulls LP via transferFrom then burns its own balance.
    function burnHeld(uint256 amount) external {
        if (msg.sender != amm) revert LPTokenOnlyAMM();
        _burn(amm, amount);
    }
}
