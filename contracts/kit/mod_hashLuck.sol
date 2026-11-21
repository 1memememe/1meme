// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 哈希彩蛋：keccak256(buyer + block.number) 末位等于 N 时，税池返还给该买家
contract HashLuckMod is IModule {
    address public token;
    bool public initialized;
    uint256 public face;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event HashHit(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 f = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        face = f > 9 ? 9 : f;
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
            emit HashHit(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        uint256 h = uint256(keccak256(abi.encodePacked(buyer, block.number)));
        if (h % 10 == face) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
