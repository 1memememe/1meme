// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 十全十美：每 10 笔买入发一次小奖（税池 10%），第 100 笔发大奖（全部税池）
contract PerfectTenMod is IModule {
    address public token;
    bool public initialized;
    uint256 public counter;
    uint256 public pot;
    uint256 public smallWins;
    uint256 public bigWins;

    event Ten(address indexed who, uint256 amount, bool big);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256) external payable override onlyToken { pot += msg.value; }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        counter += 1;
        bool big = false;
        uint256 prize = 0;
        if (counter >= 100) { big = true; prize = pot; counter = 0; }
        else if (counter % 10 == 0) { prize = pot / 10; }
        if (prize > 0) {
            pot -= prize;
            (bool ok,) = buyer.call{value: prize}("");
            if (!ok) pot += prize;
            if (big) bigWins += 1; else smallWins += 1;
            emit Ten(buyer, prize, big);
        }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
