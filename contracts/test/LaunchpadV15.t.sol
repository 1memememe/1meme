// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

import {Test} from "forge-std/Test.sol";
import {CurveTokenV5, TokenDeployerV3, LaunchpadFactoryV15} from "../LaunchpadV18.sol";

/// V15：克隆架构（每个代币 45 字节指针）
contract LaunchpadV15Test is Test {
    TokenDeployerV3 deployer;
    LaunchpadFactoryV15 factory;
    CurveTokenV5 impl;
    address platform = address(0xBEEF);
    address alice = address(0xA11CE);

    function setUp() public {
        impl = new CurveTokenV5();
        deployer = new TokenDeployerV3(platform, address(impl));
        factory = new LaunchpadFactoryV15(platform, address(deployer));
        vm.prank(platform);
        deployer.setFactory(address(factory));
        vm.deal(alice, 10 ether);
    }

    function _cfg() internal view returns (CurveTokenV5.Cfg memory) {
        address[] memory r = new address[](1);
        r[0] = platform;
        uint16[] memory sh = new uint16[](1);
        sh[0] = 10000;
        return CurveTokenV5.Cfg({
            buyTaxBps: 100,
            sellTaxBps: 100,
            decayDays: 0,
            maxTxBps: 0,
            maxWalletBps: 0,
            snipeBlocks: 0,
            snipeMaxWei: 0,
            buybackBps: 0,
            dividendBps: 0,
            jackpotBps: 0,
            burnBps: 0,
            lpBps: 0,
            creatorBps: 0,
            referralBps: 0,
            cliffDays: 0,
            lockLpDays: 0,
            router: address(0),
            progTaxEndBps: 0,
            burnAtQuote: 0,
            burnAtBps: 0,
            holdDiscountDays: 0,
            holdDiscountBps: 0,
            transferTaxBps: 0,
            rampDays: 0,
            rampStartBps: 0,
            nftGate: address(0),
            whitelistUntil: 0,
            jackpotEvery: 0,
            vestDays: 0,
            gradTarget: 15 ether,
            recips: r,
            shares: sh
        });
    }

    /// 代币只是 45 字节的指针
    function test_tokenIsTinyClone() public {
        vm.prank(alice);
        address token = factory.createToken{value: 0.001 ether}("C", "C", "{}", address(0), 0, bytes32(0), _cfg());
        uint256 size = token.code.length;
        assertGt(size, 0);
        assertLt(size, 100, "token should be a minimal proxy");
    }

    /// 创建后状态正确（初始化生效）
    function test_initializeWorks() public {
        vm.prank(alice);
        address token = factory.createToken{value: 0.003 ether}("C2", "C2", "{}", address(0), 0.002 ether, bytes32(0), _cfg());
        CurveTokenV5 t = CurveTokenV5(payable(token));
        assertEq(t.name(), "C2");
        assertEq(t.totalSupply(), t.TOTAL(), "supply not initialized");
        assertEq(t.virtualQuote(), 5 ether, "virtualQuote not initialized");
        assertGt(t.balanceOf(alice), 0, "creator buy failed");
    }

    /// 地址只由 salt 决定，可预测
    function test_predictMatches() public {
        CurveTokenV5.Cfg memory cfg = _cfg();
        bytes32 salt = keccak256("abc123");
        address predicted = factory.predictAddress("P", "P", "{}", alice, address(0), cfg, salt);
        vm.prank(alice);
        address token = factory.createToken{value: 0.002 ether}("P", "P", "{}", address(0), 0, salt, cfg);
        // salt 不是靓号 → 工厂换随机 salt，地址不同；但 predict 本身必须与 deployer 一致
        assertEq(predicted, deployer.predict(salt), "predict mismatch");
        assertTrue(token != address(0));
    }

    /// 重复初始化必须失败
    function test_cannotReinitialize() public {
        vm.prank(alice);
        address token = factory.createToken{value: 0.001 ether}("R", "R", "{}", address(0), 0, bytes32(0), _cfg());
        vm.expectRevert();
        CurveTokenV5(payable(token)).initialize("X", "X", "{}", alice, platform, address(0), _cfg());
    }

    /// 只有工厂能调用部署器
    function test_onlyFactoryCanDeploy() public {
        vm.prank(alice);
        vm.expectRevert();
        deployer.deploy("X", "X", "{}", alice, platform, address(0), _cfg(), bytes32(0));
    }
}
