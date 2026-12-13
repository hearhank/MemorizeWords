// 后台开关：在线查词与「在线编辑词条」总开关。
// 默认 false：不显示在线查词设置、编辑/新增词条的表单与所有入口，也不发起任何在线查询。
// 需要时手动把这里改成 true 再重新构建；刻意不放进设置界面，避免被普通用户改到。
// 约束：只有 service/OnlineLookup.ets 可以引用本常量，其它模块一律通过 OnlineLookup.available() 查询。
export const ONLINE_LOOKUP_ENABLED: boolean = false;
