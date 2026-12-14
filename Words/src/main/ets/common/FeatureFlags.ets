// 后台开关：在线查词与「在线编辑词条」总开关。
// 已开启：设置里可选有道 / 剑桥 / 自定义来源，编辑与新增词条的表单、所有在线入口一并可用。
// 刻意不放进设置界面，避免被普通用户改到。
// 约束：只有 service/OnlineLookup.ets 可以引用本常量，其它模块一律通过 OnlineLookup.available() 查询。
export const ONLINE_LOOKUP_ENABLED: boolean = true;
