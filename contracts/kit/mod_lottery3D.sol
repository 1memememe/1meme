// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 3D 彩票：买入金额（wei）末 3 位等于设定 3 位数 → 返税
contract Lottery3DMod is IModule {
    address public token;
    bool public initialized;
    uint256 public code;        // 0-999
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event ThreeD(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 c = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        code = (c == 0 ? 777 : (c > 999 ? 999 : c));   // 默认 777，防 0 码必中
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256 amount) external payable override onlyToken {
        pot += amount;
        if (pendingWinner != address(0)) {
            address w = pendingWinner; pendingWinner = address(0);
            uint256 prize = pot * 30 / 100; pot -= prize;   // 审计：单次最多拿池子 30%，池子不被一次性掏空
            (bool ok,) = w.call{value: prize}("");
            if (!ok) pot = prize;
            totalHits += 1;
            emit ThreeD(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        if (paid % 1000 == code) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
