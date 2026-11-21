// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 间隔彩蛋：同一买家在 X 个区块内再次买入，第二笔返税
contract GapBuyMod is IModule {
    address public token;
    bool public initialized;
    uint256 public maxGap;
    mapping(address => uint256) public lastBlock;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Gap(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        uint256 g = data.length >= 32 ? abi.decode(data, (uint256)) : 0;
        token = t;
        maxGap = g == 0 ? 5 : g;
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
            emit Gap(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256) external override onlyToken {
        uint256 lb = lastBlock[buyer];
        if (lb != 0 && block.number - lb <= maxGap) pendingWinner = buyer;
        lastBlock[buyer] = block.number;
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
