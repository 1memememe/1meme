// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 双色彩蛋：金额末位命中两个幸运位（发行价末位、发行价末位+5）之一 → 返税
contract Rainbow2Mod is IModule {
    address public token;
    bool public initialized;
    uint256 public face1;
    uint256 public face2;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Rainbow2(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        data;
        token = t;
        (bool ok, bytes memory ret) = t.staticcall(abi.encodeWithSignature("price()"));
        uint256 p = (ok && ret.length >= 32) ? abi.decode(ret, (uint256)) : 100;
        face1 = p % 10;
        face2 = (face1 + 5) % 10;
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
            emit Rainbow2(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        uint256 tail = paid % 10;
        if (tail == face1 || tail == face2) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
