// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 五连杀：同一买家连续 5 笔买入且每笔价格都更高 → 大奖（税池全给第 5 笔）
contract PentaKillMod is IModule {
    address public token;
    bool public initialized;
    address public lastBuyer;
    uint256 public lastPrice;
    uint256 public streak;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Penta(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256 amount) external payable override onlyToken {
        pot += amount;
        if (pendingWinner != address(0)) {
            address w = pendingWinner; pendingWinner = address(0);
            uint256 prize = pot; pot = 0;
            (bool ok,) = w.call{value: prize}("");
            if (!ok) pot = prize;
            totalHits += 1;
            emit Penta(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        (bool ok, bytes memory ret) = token.staticcall(abi.encodeWithSignature("price()"));
        if (!ok || ret.length < 32) return;
        uint256 p = abi.decode(ret, (uint256));
        if (buyer == lastBuyer && p > lastPrice) { streak += 1; }
        else { streak = 1; }
        lastBuyer = buyer;
        lastPrice = p;
        if (streak >= 5) { pendingWinner = buyer; streak = 0; }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
