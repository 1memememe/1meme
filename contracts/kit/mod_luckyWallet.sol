// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 幸运钱包：钱包地址末 4 位（十六进制）等于设定值 → 返税
contract LuckyWalletMod is IModule {
    address public token;
    bool public initialized;
    uint256 public code;        // 0x0000-0xFFFF
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Wallet(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 c = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        code = c > 0xFFFF ? 0xFFFF : c;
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
            emit Wallet(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if (uint256(uint160(buyer)) & 0xFFFF == code) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
