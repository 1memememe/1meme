// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {SixSix2Mod} from "../kit/mod_sixSix2.sol";
import {ThreeEightMod} from "../kit/mod_threeEight.sol";
import {LuckyEightMod} from "../kit/mod_luckyEight.sol";
import {WeekFiveMod} from "../kit/mod_weekFive.sol";
import {PriceUpMod} from "../kit/mod_priceUp.sol";
import {PriceDownMod} from "../kit/mod_priceDown.sol";

contract MockPriceToken43 {
    uint256 public price_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
    function setPrice(uint256 p) external { price_ = p; }
}

contract NewMods43Test is Test {
    MockPriceToken43 tk;
    address token;
    address alice = address(0xA11CE);

    function setUp() public {
        tk = new MockPriceToken43(100);
        token = address(tk);
        vm.deal(token, 10 ether);
        vm.deal(address(this), 10 ether);
    }

    function proxy(address impl, bytes memory data) internal returns (address) {
        return address(new ModProxy(impl, token, data));
    }
    function buy(address m, address who, uint256 toks, uint256 paid) internal {
        vm.prank(token);
        (bool ok,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", who, toks, paid)); require(ok);
    }
    function tax(address m, uint256 v) internal {
        vm.prank(token);
        (bool ok,) = m.call{value: v}(abi.encodeWithSignature("onTax(uint256)", v)); require(ok);
    }

    function test_sixSix2() public {
        address m = proxy(address(new SixSix2Mod()), "");
        vm.roll(166);
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "six six block");
    }

    function test_threeEight() public {
        address m = proxy(address(new ThreeEightMod()), "");
        buy(m, alice, 100, 138);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "three eight");
    }

    function test_luckyEight() public {
        address m = proxy(address(new LuckyEightMod()), "");
        buy(m, alice, 100, 0x18);   // hex 含 8
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "hex 8");
    }

    function test_weekFive() public {
        address m = proxy(address(new WeekFiveMod()), "");
        vm.warp(28 * 86400);   // 1970-01-29（第 5 周）
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "week five");
    }

    function test_priceUp() public {
        address m = proxy(address(new PriceUpMod()), "");
        buy(m, alice, 1, 0);       // lastPrice=100
        tk.setPrice(106);          // +6%
        buy(m, alice, 1, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "price up");
    }

    function test_priceDown() public {
        address m = proxy(address(new PriceDownMod()), "");
        buy(m, alice, 1, 0);       // lastPrice=100
        tk.setPrice(94);           // -6%
        buy(m, alice, 1, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "price down");
    }
}
