// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 骰子对决：买入金额（wei）末位等于发行价末位时中奖，税池返还
contract DiceDuelMod is IModule {
    address public token;
    bool public initialized;
    uint256 public face;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Duel(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
        (bool ok, bytes memory ret) = t.staticcall(abi.encodeWithSignature("price()"));
        uint256 p = (ok && ret.length >= 32) ? abi.decode(ret, (uint256)) : 6250000000;
        face = p % 10;
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256 amount) external payable override onlyToken {
        pot += amount;
        if (pendingWinner != address(0)) {
            address w = pendingWinner; pendingWinner = address(0);
            uint256 prize = pot * 30 / 100; pot -= prize;   // 铁律：单次最多发税池 30%
            (bool ok,) = w.call{value: prize}("");
            if (!ok) pot = prize;
            totalHits += 1;
            emit Duel(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        if (paid % 10 == face) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
