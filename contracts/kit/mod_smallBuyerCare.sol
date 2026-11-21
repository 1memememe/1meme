// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {IModule} from "./IModule.sol";

/// 小额关爱：单笔 ≤ X 的买入累计满 N 笔，第 N 笔买家拿走税池
contract SmallBuyerCareMod is IModule {
    address public token;
    bool public initialized;
    uint256 public maxWei;
    uint256 public every;
    uint256 public counter;
    address public pendingWinner;
    uint256 public pot;
    uint256 public totalHits;

    event Care(address indexed who, uint256 amount);

    function init(address t, bytes memory data) external {
        require(!initialized, "init");
        initialized = true;
        if (data.length >= 64) {
            (uint256 mx, uint256 n) = abi.decode(data, (uint256, uint256));
            maxWei = mx == 0 ? 0.01 ether : mx;
            every = n == 0 ? 50 : n;
        } else {
            maxWei = 0.01 ether;
            every = 50;
        }
        token = t;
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
            emit Care(w, prize);
        }
    }

    function onBuy(address buyer, uint256, uint256 paid) external override onlyToken {
        if (paid <= maxWei) {
            counter += 1;
            if (counter >= every) { counter = 0; pendingWinner = buyer; }
        }
    }

    function onSell(address, uint256, uint256) external override onlyToken {}
    function onGraduated(address, uint256) external override onlyToken {}

    receive() external payable {}
}
