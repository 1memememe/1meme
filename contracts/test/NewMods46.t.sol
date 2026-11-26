// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {PriceSixMod} from "../kit/mod_priceSix.sol";
import {BlockSixMod} from "../kit/mod_blockSix.sol";
import {HexBMod} from "../kit/mod_hexB.sol";
import {TripleSixMod} from "../kit/mod_tripleSix.sol";
import {MonthSixMod} from "../kit/mod_monthSix.sol";
import {LuckySixMod} from "../kit/mod_luckySix.sol";

contract MockPriceToken46 {
    uint256 public price_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
    function setPrice(uint256 p) external { price_ = p; }
}

contract NewMods46Test is Test {
    MockPriceToken46 tk;
    address token;
    address alice = address(0xA11CE);

    function setUp() public {
        tk = new MockPriceToken46(100);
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

    function test_priceSix() public {
        address m = proxy(address(new PriceSixMod()), "");
        tk.setPrice(106);
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "price six");
    }

    function test_blockSix() public {
        address m = proxy(address(new BlockSixMod()), "");
        vm.roll(106);
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "block six");
    }

    function test_hexB() public {
        address m = proxy(address(new HexBMod()), "");
        buy(m, alice, 100, 0x1B);   // hex 含 B
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "hex B");
    }

    function test_tripleSix() public {
        address m = proxy(address(new TripleSixMod()), "");
        buy(m, alice, 100, 666);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "triple six");
    }

    function test_monthSix() public {
        address m = proxy(address(new MonthSixMod()), "");
        vm.warp(151 * 86400);   // 1970-06-01
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "month six");
    }

    function test_luckySix() public {
        address m = proxy(address(new LuckySixMod()), "");
        buy(m, alice, 100, 188);   // 末两位 88
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "lucky six");
    }
}
