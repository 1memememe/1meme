// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 哈希对子：keccak256(buyer+block.number) 末两位相同（00,11…99）→ 返税
contract HashPairMod is IModule {
    address public token;
    bool public initialized;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Pair(address indexed who, uint256 amount);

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
            emit Pair(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        uint256 h = uint256(keccak256(abi.encodePacked(buyer, block.number)));
        uint256 d1 = h % 10;
        uint256 d2 = (h / 10) % 10;
        if (d1 == d2) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
