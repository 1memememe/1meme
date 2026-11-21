// SPDX-License-Identifier: MIT
pragma solidity 0.8.24;

/// 模块接口：内核只会在固定时机调用这些函数
/// 模块拿不到内核状态，也改不了税率/总量/暂停
interface IModule {
    /// 收到自己那份税（BNB 或 quote 币）
    function onTax(uint256 amount) external payable;
    /// 有人买入完成后（第三参 = 买家实付 BNB 毛额 msg.value，非税）
    function onBuy(address buyer, uint256 tokensOut, uint256 paidValue) external;
    /// 有人卖出完成后
    function onSell(address seller, uint256 tokensIn, uint256 taxPaid) external;
    /// 毕业后
    function onGraduated(address pair, uint256 liquidity) external;
}
