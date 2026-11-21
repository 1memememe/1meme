// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 燃烧派对：每 N 笔买入触发一次派对，把累计税烧进黑洞（0xdead）
contract BurnPartyMod is IModule {
    address public token;
    bool public initialized;
    uint256 public every;
    uint256 public counter;
    uint256 public pot;
    uint256 public totalBurned;
    address public constant DEAD = address(0xdEaD);

    event Party(uint256 burned);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 _n = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        every = _n == 0 ? 10 : _n;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address, uint256, uint256) external override onlyToken {
        counter += 1;
        if (counter >= every && pot > 0) {
            counter = 0;
            uint256 burn = pot; pot = 0;
            (bool ok,) = DEAD.call{value: burn}("");
            if (!ok) pot = burn;
            totalBurned += burn;
            emit Party(burn);
        }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
