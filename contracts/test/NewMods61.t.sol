// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;
import {Test} from "forge-std/Test.sol";
import {ModProxy} from "../kit/ModProxy.sol";
import {BuyCountShareMod} from "../kit/mod_buyCountShare.sol";
import {BuySpendShareMod} from "../kit/mod_buySpendShare.sol";
import {TeamGradBonusMod} from "../kit/mod_teamGradBonus.sol";
import {SeasonPointsMod} from "../kit/mod_seasonPoints.sol";
import {AntiPaperHandMod} from "../kit/mod_antiPaperHand.sol";

/// V2.1：按次/按花费分红实时化 + 团队奖周期滚动
contract NewMods61Test is Test {
    address token = address(0x700E1);
    address alice = address(0xA11CE);
    address bob = address(0xB0B);
    address carol = address(0xC0C);

    function setUp() public {
        vm.deal(token, 10 ether);
        vm.deal(address(this), 10 ether);
    }

    function test_buyCountShare_live() public {
        address payable m = payable(address(new ModProxy(address(new BuyCountShareMod()), token, "")));
        // alice 买 2 次，bob 买 1 次
        vm.prank(token); (bool o1,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 0, 1 ether)); require(o1);
        vm.prank(token); (bool o2,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 0, 1 ether)); require(o2);
        vm.prank(token); (bool o3,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", bob, 0, 1 ether)); require(o3);
        // 税 0.3 ether → 每次购买 0.1
        vm.prank(token); (bool o4,) = m.call{value: 0.3 ether}(abi.encodeWithSignature("onTax(uint256)", 0.3 ether)); require(o4);
        assertEq(BuyCountShareMod(m).claimable(alice), 0.2 ether, "alice 2/3");
        assertEq(BuyCountShareMod(m).claimable(bob), 0.1 ether, "bob 1/3");
        // 内盘就能领（无需毕业）
        vm.prank(alice); (bool o5,) = m.call(abi.encodeWithSignature("claim()")); require(o5);
        assertEq(alice.balance, 0.2 ether, "alice claimed live");
    }

    function test_buySpendShare_live() public {
        address payable m = payable(address(new ModProxy(address(new BuySpendShareMod()), token, "")));
        vm.prank(token); (bool o1,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 0, 3 ether)); require(o1);
        vm.prank(token); (bool o2,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", bob, 0, 1 ether)); require(o2);
        vm.prank(token); (bool o3,) = m.call{value: 0.4 ether}(abi.encodeWithSignature("onTax(uint256)", 0.4 ether)); require(o3);
        assertEq(BuySpendShareMod(m).claimable(alice), 0.3 ether, "alice 3/4");
        assertEq(BuySpendShareMod(m).claimable(bob), 0.1 ether, "bob 1/4");
        vm.prank(bob); (bool o4,) = m.call(abi.encodeWithSignature("claim()")); require(o4);
        assertEq(bob.balance, 0.1 ether, "bob claimed live");
    }

    function test_teamGradBonus_weekly() public {
        address payable m = payable(address(new ModProxy(address(new TeamGradBonusMod()), token, "")));
        // alice 绑 bob；bob 绑 carol → 3 级团队
        vm.prank(alice); (bool b1,) = m.call(abi.encodeWithSignature("bindBatch(address[])", toArr(bob))); require(b1);
        vm.prank(bob); (bool b2,) = m.call(abi.encodeWithSignature("bindBatch(address[])", toArr(carol))); require(b2);
        vm.prank(token); (bool o1,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", carol, 0, 1 ether)); require(o1);
        vm.prank(token); (bool o2,) = m.call{value: 1 ether}(abi.encodeWithSignature("onTax(uint256)", 1 ether)); require(o2);
        // 毕业（周期内）不结算
        vm.prank(token); (bool o3,) = m.call(abi.encodeWithSignature("onGraduated(address,uint256)", address(0), 0)); require(o3);
        assertEq(TeamGradBonusMod(m).round(), 0, "mid-period graduation no settle");
        // 8 天后滚动：bob 团队业绩最高（bob 1 + carol 1 = 2）
        vm.warp(8 days);
        uint256 a0 = alice.balance;
        uint256 b0 = bob.balance;
        vm.prank(token); (bool o4,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", carol, 0, 1 ether)); require(o4);
        assertEq(bob.balance - b0, 0.5 ether, "bob top 50%");
        assertEq(alice.balance - a0, 0.3 ether, "alice 2nd 30%");
        assertEq(TeamGradBonusMod(m).round(), 1, "round 1");
        assertEq(TeamGradBonusMod(m).teamVolume(bob), 1 ether, "old volume cleared, new round counting");
    }

    function toArr(address a) internal pure returns (address[] memory arr) {
        arr = new address[](1);
        arr[0] = a;
    }
}

/// 追加：seasonPoints / antiPaperHand 实时版回归
contract NewMods61BTest is Test {
    address token = address(0x700E1);
    address alice = address(0xA11CE);
    address bob = address(0xB0B);

    function setUp() public {
        vm.deal(token, 10 ether);
        vm.deal(address(this), 10 ether);
    }

    function test_seasonPoints_live() public {
        address payable m = payable(address(new ModProxy(address(new SeasonPointsMod()), token, "")));
        vm.prank(token); (bool o1,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 0, 3 ether)); require(o1);
        vm.prank(token); (bool o2,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", bob, 0, 1 ether)); require(o2);
        vm.prank(token); (bool o3,) = m.call{value: 0.4 ether}(abi.encodeWithSignature("onTax(uint256)", 0.4 ether)); require(o3);
        assertEq(SeasonPointsMod(m).claimable(alice), 0.3 ether, "alice 3/4 live");
        assertEq(SeasonPointsMod(m).claimable(bob), 0.1 ether, "bob 1/4 live");
        vm.prank(alice); (bool o4,) = m.call(abi.encodeWithSignature("claim()")); require(o4);
        assertEq(alice.balance, 0.3 ether, "alice claimed live");
    }

    function test_antiPaperHand_live() public {
        address payable m = payable(address(new ModProxy(address(new AntiPaperHandMod()), token, "")));
        vm.prank(token); (bool o1,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", alice, 100e18, 0)); require(o1);
        vm.prank(token); (bool o2,) = m.call(abi.encodeWithSignature("onBuy(address,uint256,uint256)", bob, 100e18, 0)); require(o2);
        vm.prank(token); (bool o3,) = m.call{value: 0.4 ether}(abi.encodeWithSignature("onTax(uint256)", 0.4 ether)); require(o3);
        // bob 卖出 → 纸手，份额清零
        vm.prank(token); (bool o4,) = m.call(abi.encodeWithSignature("onSell(address,uint256,uint256)", bob, 100e18, 0)); require(o4);
        vm.prank(token); (bool o5,) = m.call{value: 0.4 ether}(abi.encodeWithSignature("onTax(uint256)", 0.4 ether)); require(o5);
        // 第一笔税：各 0.2；第二笔税：alice 全得 0.4
        assertEq(AntiPaperHandMod(m).claimable(alice), 0.6 ether, "alice loyal 0.2+0.4");
        assertEq(AntiPaperHandMod(m).claimable(bob), 0.2 ether, "bob earned before selling");
        vm.prank(alice); (bool o6,) = m.call(abi.encodeWithSignature("claim()")); require(o6);
        assertEq(alice.balance, 0.6 ether, "alice claimed");
    }
}
