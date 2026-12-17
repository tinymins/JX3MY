# 缘起装备统计与导出格式

装备统计的“导出”保留原有的装备数组与压缩格式。每次导出当前选中的一套装备；装备详情来自该角色最近一次采集的快照，不是实时持续更新的数据。

## 解码

插件环境中使用：

```lua
local equipment, err = MY_RoleStatistics_EquipData.DecodeExport(exportText)
if not equipment then
    -- err 为 invalid_text / invalid_data / invalid_item / invalid_array /
    -- unsupported_version / invalid_field:* / invalid_diamonds / invalid_detail
    return
end
for _, item in ipairs(equipment) do
    if item.bDetailAvailable then
        local detail = item.tEquipDetail
        -- 基础品质 + 升品增量 = 当前品质；不是角色等级或升品次数。
        local level = detail.nEffectiveLevel
        local reforge = detail.tMagicChange
    end
end
```

底层沿用 `MY.CompressLUAData` / `MY.DecompressLUAData`：引擎 Lua 数据序列化、zlib 压缩、URI Base64 编码。不是直接对 JSON 做 Base64；外部消费者应遵循插件现有编码实现，不能用 JSON 解析解压后的 Lua 文本。

当前仓库没有另一个消费此装备导出的导入器；本次提供上述解码入口并验证往返。第三方配装工具需要自行读取新增字段；旧工具不会自动获得镕铸和升品计算能力。

## 兼容字段

原数组结构与字段不变：`nPos`、`dwTabType`、`dwTabIndex`、`dwTabSubIndex`、`nStackNum`、`nStrengthLevel`、`nDurability`、`aDiamondEnchant`、`dwPermanentEnchantID`、`dwTemporaryEnchantID`、`dwItemFEAEnchantID`，以及模板信息 `nMaxStrengthLevel/nMaxDurability/nQuality`。

- `nStrengthLevel`、`aDiamondEnchant`、`dwItemFEAEnchantID` 表示采集时适用的值。最后一个字段名字虽带 Item，仍沿用旧导出含义；装备本身的五彩石另见 `tColorDiamond.dwItemEnchantID`。
- `aDiamondEnchant[1]` 对应孔位0，后续依次递增；0表示该孔没有有效镶嵌效果。
- `dwPermanentEnchantID` 是小附魔，`dwTemporaryEnchantID` 是大附魔；0表示没有。保留ID即可在对应客户端数据表中查询完整定义。
- 空装备位仍只有位置等原有字段，不伪造装备详情。
- 重制版继续原有导出结构；缘起有装备记录的条目增加 `nDataVersion=2`、`nSnapshotTime`、`nSuitIndex`（1起）、`nInventoryBox`、`bDetailAvailable`、`tEquipDetail`。
- 旧记录没有新详情时 `bDetailAvailable=false`，保留已保存的原字段；不能把缺失字段解释为数值0。登录对应角色重新采集才能补齐。

## tEquipDetail（nVersion=1）

| 字段 | 含义 |
| --- | --- |
| nBaseLevel / nGrowthLevel / nMaxGrowthLevel | 基础品质、已升品增量、最多可升品增量；最大品质为基础品质加最大增量 |
| nEffectiveLevel | 当前品质：基础品质加已升品增量 |
| bGrowthAvailable | 是否实际取得升品字段；false时不可臆造升品状态 |
| nItemStrengthLevel / nBoxStrengthLevel / nBoxStrengthQuality | 装备自身精炼、装备栏精炼及装备栏支持品质 |
| nStrengthLevel / nMaxStrengthLevel | 按官方品质条件与精炼上限计算后的有效等级、模板精炼上限 |
| bEquipped | 采集时是否位于当前穿戴容器 |
| bBoxStrengthAvailable / bBoxDiamondAvailable | 对应装备栏接口是否可用；不可用会在界面提示，保留物品自身数据 |
| aDiamond | 每孔明细：nSlotIndex（0起）、dwItemEnchantID、dwBoxEnchantID、nBoxQuality、dwAdaptedEnchantID、bBoxInvalid、dwEffectiveEnchantID |
| tColorDiamond | 五彩石的物品值、栏位值、有效值与属性；见下文 |
| tMagicChange | 镕铸原始信息与属性；见下文 |
| tPermanentEnchant / tTemporaryEnchant | 附魔ID、描述、属性和采集时状态；见下文 |

精炼与五行石按当前官方RefinePanel的共享装备栏规则及品质限制计算，包括备用装备的预览；五彩石遵循ColorDiamondBidding的不同规则：只有当前穿戴的近身武器/重剑使用栏位与物品五彩石择优，备用武器保留自身五彩石。

### 五彩石

`dwItemEnchantID`、`dwBoxEnchantID`、`dwEffectiveEnchantID` 分别为装备自身、当前选用栏位及择优后的ID。`bBoxAvailable` 表示接口可用，`bBoxApplied` 表示当前记录实际应用了栏位五彩石。

`aAttributes` 保存潜在属性（nID/nValue1/nValue2）及原始 `nAttributeIndex`（0起）。只有 `bActivationAvailable=true` 时才记录每条 `bActive`。若客户端没有向插件开放激活判断，**不将潜在属性当成已激活属性**；未提供激活状态时字段缺省，不能解释为false或true。

### 镕铸

- `bPresent`：是否存在目标属性。
- `nSourceAttributeID/nTargetAttributeID/nSourcePercent/nTargetPercent`：`GetChangeInfo` 的四个原始返回值，不改单位。
- `nCoefficient`：`GetChangeCof` 的原始值，可能是小数（如119.93670886076）；不取整，也不擅自转成1.2。
- `nLevel`：按官方逻辑选择与原始系数绝对差最小的档位（60/65/70/75/80/85/90/100/120对应1—9）；例如119.93670886076对应9。已有快照在显示和导出副本中按原始系数补正，不改写数据库。
- `aAttributes`：镕铸目标属性；`aStrengthAttributes`：有效精炼等级下的镕铸目标属性；`aSourceAttributes`：有效精炼等级下的镕铸来源属性（已转化后）。
- 属性数组保存 `nID/nValue1/nValue2`，数值为引擎原始单位，展示格式化使用副本，不修改导出值。这里不是“镕铸前原始属性”快照。

### 大小附魔

两个对象均有 `dwID`、`szDescription`（可能含官方富文本）、`aAttributes`（nID/nValue1/nValue2）。查不到描述时仍保留ID和可读属性，不能据此判断没有附魔。

大附魔额外保存 `bValid` 与 `nLeftSeconds`；均为采集时状态。0秒不自行等同于附魔不存在，描述/用途按官方规则判断。离线过时数据不可当成实时有效状态。

## 存储与验证

新增详情复用 `EquipItems.extra` 保存JSON，无数据库重建或删档。旧字段继续写入SQL原列。鼠标提示采集时补传实际容器与格子，保留官方镕铸、升品及栏位五彩石提示。

本地验证覆盖实际FlushDB与UpdateItems片段、JSON往返、原库zlib/Base64压缩导出往返、旧数据、无附魔、品质不足、备用武器、缺失石头模板和重制版结构。游戏内API和显示仍需用实物装备回测。
