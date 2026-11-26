// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {TenPercentMod} from "../kit/mod_tenPercent.sol";
import {LuckyRemainderMod} from "../kit/mod_luckyRemainder.sol";
import {HexSevenMod} from "../kit/mod_hexSeven.sol";
import {Milestone200Mod} from "../kit/mod_milestone200.sol";
import {FlatLineMod} from "../kit/mod_flatLine.sol";
import {WhisperMod} from "../kit/mod_whisper.sol";

contract MockPriceToken32 {
    uint256 public price_;
    constructor(uint256 p) { price_ = p; }
    function price() external view returns (uint256) { return price_; }
    function setPrice(uint256 p) external { price_ = p; }
}

contract NewMods32Test is Test {
    MockPriceToken32 tk;
    address token;
    address alice = address(0xA11CE);
    address bob = address(0xB0B);

    function setUp() public {
        tk = new MockPriceToken32(100);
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
    function grad(address m) internal {
        vm.prank(token);
        (bool ok,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0)); require(ok);
    }

    function test_tenPercent() public {
        address m = proxy(address(new TenPercentMod()), "");
        tk.setPrice(95);   // 95%
        buy(m, alice, 100, 0);
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.2 ether, "ten percent");
    }

    function test_luckyRemainder() public {
        address m = proxy(address(new LuckyRemainderMod()), abi.encode(uint256(7)));
        buy(m, alice, 100, 207);   // 207 % 100 = 7
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "remainder");
    }

    function test_hexSeven() public {
        address m = proxy(address(new HexSevenMod()), "");
        buy(m, alice, 100, 0x70);   // hex 含 7
        uint256 before = alice.balance;
        tax(m, 0.2 ether);
        assertEq(alice.balance - before, 0.06 ether, "hex seven");
    }

    function test_milestone200() public {
        address m = proxy(address(new Milestone200Mod()), "");
        tax(m, 0.2 ether);
        for (uint256 i = 0; i < 199; i++) buy(m, alice, 1, 0);
        uint256 before = bob.balance;
        buy(m, bob, 1, 0);   // 第 200 笔
        tax(m, 0.1 ether);
        assertEq(bob.balance - before, 0.3 ether, "200th gets all");
    }

    function test_flatLine() public {
        address m = proxy(address(new FlatLineMod()), "");
        buy(m, alice, 1, 0);   // price 100
        buy(m, bob, 1, 0);     // price 100 相同
        uint256 before = bob.balance;
        tax(m, 0.2 ether);
        assertEq(bob.balance - before, 0.2 ether, "flat line");
    }

    function test_whisper() public {
        address m = proxy(address(new WhisperMod()), "");
        buy(m, alice, 1, 0.1 ether);
        buy(m, bob, 1, 0.01 ether);   // 更安静
        tax(m, 0.3 ether);
        uint256 before = bob.balance;
        grad(m);
        assertEq(bob.balance - before, 0.3 ether, "whisper");
    }
}
