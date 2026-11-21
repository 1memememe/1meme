// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 区块彩票：买入时区块号尾数与目标一致 → 中奖，税池全退给该买家
contract BlockLottoMod is IModule {
    address public token;
    bool public initialized;
    uint256 public target;      // 尾数（如 111 表示 block.number % 1000 == 111）
    uint256 public mod;         // 模数（10/100/1000…）
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalWins;

    event Lotto(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 _t = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        target = _t == 0 ? 1 : _t;
        // 按尾数位数定模：1→10，11→100，111→1000
        uint256 x = target; mod = 10;
        while (x >= 10) { x /= 10; mod *= 10; }
    }

    modifier onlyToken() { require(msg.sender == token, "only token"); _; }

    function onTax(uint256 amount) external payable override onlyToken {
        pot += amount;
        if (pendingWinner != address(0)) {
            address w = pendingWinner; pendingWinner = address(0);
            uint256 prize = pot; pot = 0;
            (bool ok,) = w.call{value: prize}("");
            if (!ok) pot = prize;
            totalWins += 1;
            emit Lotto(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        if (block.number % mod == target) pendingWinner = buyer;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
