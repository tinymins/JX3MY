local X = MY
local E = {}
MY_RoleStatistics_EquipData = E

local REFORGE_LEVELS = {}
for level, coefficient in ipairs({60, 65, 70, 75, 80, 85, 90, 100, 120}) do
	REFORGE_LEVELS[coefficient] = level
end

local function GetReforgeLevel(coefficient)
	if type(coefficient) ~= 'number' or coefficient <= 0 then
		return nil
	end
	local distance, result = 10000, nil
	for value, level in pairs(REFORGE_LEVELS) do
		local delta = math.abs(coefficient - value)
		if delta < distance then
			distance, result = delta, level
		end
	end
	return result
end

local function CopyAttributes(attrs)
	local result = {}
	for _, attr in pairs(attrs or {}) do
		table.insert(result, {nID = attr.nID, nValue1 = attr.nValue1, nValue2 = attr.nValue2})
	end
	return result
end

local function CaptureEnchant(id)
	return {
		dwID = id or 0,
		szDescription = id and id ~= 0 and X.Table.GetCommonEnchantDesc(id) or '',
		aAttributes = id and id ~= 0 and CopyAttributes(GetItemEnchantAttrib(id)) or {},
	}
end

function E.Capture(item, player, box, slot)
	local info = GetItemInfo(item.dwTabType, item.dwIndex)
	local t = {
		nVersion = 1,
		nBaseLevel = item.nLevel,
		nGrowthLevel = item.nGrowthLevel,
		nMaxGrowthLevel = item.nMaxGrowthLevel,
		nItemStrengthLevel = item.nStrengthLevel,
		nMaxStrengthLevel = info.nMaxStrengthLevel,
		nStrengthLevel = item.nStrengthLevel,
		bEquipped = box == INVENTORY_INDEX.EQUIP,
		aDiamond = {},
		tPermanentEnchant = CaptureEnchant(item.dwPermanentEnchantID),
		tTemporaryEnchant = CaptureEnchant(item.dwTemporaryEnchantID),
	}
	t.nEffectiveLevel = t.nBaseLevel + (t.nGrowthLevel or 0)
	t.bGrowthAvailable = t.nGrowthLevel ~= nil and t.nMaxGrowthLevel ~= nil
	t.bBoxStrengthAvailable = type(player.GetEquipBoxStrength) == 'function'
	if t.bBoxStrengthAvailable then
		t.nBoxStrengthLevel, t.nBoxStrengthQuality = player.GetEquipBoxStrength(slot)
		if t.nEffectiveLevel <= t.nBoxStrengthQuality and t.nBoxStrengthLevel >= t.nItemStrengthLevel then
			t.nStrengthLevel = math.min(t.nBoxStrengthLevel, t.nMaxStrengthLevel)
		end
	end
	t.bBoxDiamondAvailable = type(player.GetEquipBoxMountDiamondEnchantID) == 'function'
		and type(item.GetAdaptedDiamondEnchantID) == 'function'
	for i = 0, item.GetSlotCount() - 1 do
		local d = {nSlotIndex = i, dwItemEnchantID = item.GetMountDiamondEnchantID(i)}
		d.dwEffectiveEnchantID = d.dwItemEnchantID
		if t.bBoxDiamondAvailable then
			d.dwBoxEnchantID, d.nBoxQuality = player.GetEquipBoxMountDiamondEnchantID(slot, i)
			d.dwAdaptedEnchantID = item.GetAdaptedDiamondEnchantID(i, t.nEffectiveLevel, d.dwBoxEnchantID)
			d.bBoxInvalid = d.dwAdaptedEnchantID == d.dwBoxEnchantID and t.nEffectiveLevel > d.nBoxQuality
			d.dwEffectiveEnchantID = d.bBoxInvalid and 0 or d.dwAdaptedEnchantID
		end
		table.insert(t.aDiamond, d)
	end
	local c = {dwItemEnchantID = item.GetMountFEAEnchantID() or 0}
	c.dwEffectiveEnchantID = c.dwItemEnchantID
	local weapon = slot == EQUIPMENT_INVENTORY.MELEE_WEAPON or slot == EQUIPMENT_INVENTORY.BIG_SWORD
	c.bBoxAvailable = type(player.GetSelectEquipBoxColorDiamondEnchantID) == 'function'
		and type(player.GetBestColorDiamondEnchantID) == 'function'
	c.bBoxApplied = t.bEquipped and weapon and c.bBoxAvailable
	if c.bBoxApplied then
		c.dwBoxEnchantID = player.GetSelectEquipBoxColorDiamondEnchantID(slot) or 0
		c.dwEffectiveEnchantID = player.GetBestColorDiamondEnchantID(c.dwBoxEnchantID, c.dwItemEnchantID)
	end
	c.aAttributes = {}
	c.bActivationAvailable = type(GetFEAActiveFlag) == 'function'
	if c.dwEffectiveEnchantID ~= 0 then
		for index, attr in pairs(GetFEAInfoByEnchantID(c.dwEffectiveEnchantID) or {}) do
			local a = {nID = attr.nID, nValue1 = attr.nValue1, nValue2 = attr.nValue2, nAttributeIndex = tonumber(index) - 1}
			if c.bActivationAvailable then
				a.bActive = GetFEAActiveFlag(player.dwID, box, slot, a.nAttributeIndex)
			end
			table.insert(c.aAttributes, a)
		end
	end
	t.tColorDiamond = c
	local m = {}
	m.nSourceAttributeID, m.nTargetAttributeID, m.nSourcePercent, m.nTargetPercent = item.GetChangeInfo()
	m.nCoefficient = item.GetChangeCof()
	m.aAttributes = CopyAttributes(item.GetChangeAttrib())
	m.aSourceAttributes = {}
	for _, attr in ipairs(CopyAttributes(item.GetMagicAttribByStrengthLevel(t.nStrengthLevel))) do
		if attr.nID == m.nSourceAttributeID then
			table.insert(m.aSourceAttributes, attr)
		end
	end
	m.nLevel = GetReforgeLevel(m.nCoefficient)
	m.aStrengthAttributes = CopyAttributes(item.GetChangeAttribByStrengthLevel(t.nStrengthLevel))
	m.bPresent = type(m.nTargetAttributeID) == 'number' and m.nTargetAttributeID > 0
	t.tMagicChange = m
	if t.tTemporaryEnchant.dwID ~= 0 then
		t.tTemporaryEnchant.nLeftSeconds = item.GetTemporaryEnchantLeftSeconds()
		t.tTemporaryEnchant.bValid = player.IsTempEnchantValid(t.tTemporaryEnchant.dwID)
	end
	return t
end

function E.IsDetail(t)
	if type(t) ~= 'table' or t.nVersion ~= 1 then
		return false
	end
	for _, key in ipairs({'nBaseLevel', 'nEffectiveLevel', 'nItemStrengthLevel', 'nMaxStrengthLevel', 'nStrengthLevel'}) do
		if type(t[key]) ~= 'number' then
			return false
		end
	end
	if type(t.aDiamond) ~= 'table' or type(t.tMagicChange) ~= 'table' or type(t.tColorDiamond) ~= 'table'
		or type(t.tPermanentEnchant) ~= 'table' or type(t.tTemporaryEnchant) ~= 'table' then return false end
	if type(t.tPermanentEnchant.dwID) ~= 'number' or type(t.tTemporaryEnchant.dwID) ~= 'number'
		or type(t.tColorDiamond.dwEffectiveEnchantID) ~= 'number' then return false end
	for _, d in pairs(t.aDiamond) do
		if type(d) ~= 'table' or type(d.nSlotIndex) ~= 'number' or type(d.dwEffectiveEnchantID) ~= 'number' then
			return false
		end
	end
	if t.bGrowthAvailable and (type(t.nGrowthLevel) ~= 'number' or type(t.nMaxGrowthLevel) ~= 'number') then
		return false
	end
	return true
end

function E.ApplyToRecord(t, record)
	record.strength = t.nStrengthLevel
	record.diamond_enchant = {}
	for i, d in ipairs(t.aDiamond) do record.diamond_enchant[i] = d.dwEffectiveEnchantID end
	record.fea_enchant = t.tColorDiamond.dwEffectiveEnchantID
end

function E.AppendSummary(xml, t, L, formatAttribute)
	local function line(text)
		table.insert(xml, X.CONSTANT.XML_LINE_BREAKER)
		table.insert(xml, GetFormatText(text, 113))
	end
	local function attributeName(id)
		local text = GetAttributeString and GetAttributeString(id, 0, 0) or ''
		for _, marker in ipairs({L['Attribute rating increase'], L['Attribute increase'], '+'}) do
			local pos = text:find(marker, 1, true)
			if pos and pos > 1 then
				return text:sub(1, pos - 1)
			end
		end
		return text ~= '' and text or L('Attribute %d', id)
	end
	if not E.IsDetail(t) then
		line(L['Equipment detail not collected; log in again to refresh.'])
		return
	end
	if t.bGrowthAvailable then
		if t.nGrowthLevel > 0 then
			line(L('Quality: %d (+%d) / %d', t.nEffectiveLevel, t.nGrowthLevel, t.nBaseLevel + t.nMaxGrowthLevel))
		end
	else
		line(L['Quality growth data unavailable'])
	end
	if not t.bBoxStrengthAvailable or not t.bBoxDiamondAvailable then
		line(L['Equipment box data unavailable'])
	end
	local m = t.tMagicChange
	if m and m.bPresent then
		line(L('Reforge: %s -> %s (tier %s)', attributeName(m.nSourceAttributeID),
			attributeName(m.nTargetAttributeID), tostring(GetReforgeLevel(m.nCoefficient) or m.nLevel or '?')))
	end
	local commonEnchant = X.GetGameTable('CommonEnchant', true)
	for _, entry in ipairs({{L['Permanent enchant'], t.tPermanentEnchant}, {L['Temporary enchant'], t.tTemporaryEnchant}}) do
		local e = entry[2]
		if e.dwID ~= 0 then
			local info = commonEnchant and commonEnchant:Search(e.dwID)
			local icon = info and info.nIconID
			if not icon or icon == 0 then
				icon = 18500
			end
			table.insert(xml, X.CONSTANT.XML_LINE_BREAKER)
			table.insert(xml, string.format('<image>w=20 h=20 path="fromiconid" frame=%d </image>', icon))
			if info and info.enchant_title and info.enchant_title ~= '' then
				table.insert(xml, GetFormatText(info.enchant_title, 113))
			elseif e.szDescription and e.szDescription ~= '' then
				table.insert(xml, e.szDescription)
			else
				local count = #xml
				for _, attr in ipairs(e.aAttributes or {}) do
					local text = formatAttribute(X.Clone(attr))
					if text and text ~= '' then
						table.insert(xml, text)
					end
				end
				if #xml == count then
					table.insert(xml, GetFormatText(entry[1] .. ': ID ' .. e.dwID, 113))
				end
			end
		end
	end
	if t.bEquipped and not t.tColorDiamond.bBoxAvailable then
		line(L['Equipment box color diamond data unavailable'])
	end
end

function E.Export(record)
	local result = {
		dwTabType = record.tabtype, dwTabIndex = record.tabindex, dwTabSubIndex = record.tabsubindex,
		nStackNum = record.stacknum, nStrengthLevel = record.strength, nDurability = record.durability,
		aDiamondEnchant = X.Clone(record.diamond_enchant), dwPermanentEnchantID = record.permanent_enchant,
		dwTemporaryEnchantID = record.temporary_enchant, dwItemFEAEnchantID = record.fea_enchant,
	}
	if X.IS_CLASSIC then
		result.nDataVersion = 2
		result.nSnapshotTime = record.time
		result.nSuitIndex = record.suitindex
		result.nInventoryBox = record.boxtype
		result.tEquipDetail = X.Clone(record.equip_detail)
		result.bDetailAvailable = E.IsDetail(record.equip_detail)
		if result.bDetailAvailable then
			local m = result.tEquipDetail.tMagicChange
			m.nLevel = GetReforgeLevel(m.nCoefficient) or m.nLevel
		end
	end
	return result
end

-- Decode the existing compressed Lua array; version 2 adds per-item snapshots.
function E.DecodeExport(text)
	if type(text) ~= 'string' or #text == 0 or #text > 2097152 then
		return nil, 'invalid_text'
	end
	local ok, data = pcall(X.DecompressLUAData, text)
	if not ok or type(data) ~= 'table' then
		return nil, 'invalid_data'
	end
	local count = 0
	for index, value in pairs(data) do
		if type(index) ~= 'number' or index < 1 or index % 1 ~= 0 or type(value) ~= 'table' then
			return nil, 'invalid_item'
		end
		count = count + 1
	end
	if count == 0 or count ~= #data then
		return nil, 'invalid_array'
	end
	for _, item in ipairs(data) do
		if item.nDataVersion ~= nil and item.nDataVersion ~= 2 then
			return nil, 'unsupported_version'
		end
		for _, key in ipairs({'nPos', 'dwTabType', 'dwTabIndex', 'dwTabSubIndex', 'nStackNum', 'nStrengthLevel',
			'nDurability', 'dwPermanentEnchantID', 'dwTemporaryEnchantID', 'dwItemFEAEnchantID', 'nSnapshotTime', 'nSuitIndex', 'nInventoryBox'}) do
			if item[key] ~= nil and type(item[key]) ~= 'number' then
				return nil, 'invalid_field:' .. key
			end
		end
		if item.aDiamondEnchant ~= nil then
			if type(item.aDiamondEnchant) ~= 'table' then
				return nil, 'invalid_diamonds'
			end
			for k, v in pairs(item.aDiamondEnchant) do
				if type(k) ~= 'number' or k < 1 or k % 1 ~= 0 or type(v) ~= 'number' then
					return nil, 'invalid_diamonds'
				end
			end
		end
		local t = item.tEquipDetail
		if t ~= nil and not E.IsDetail(t) then
			return nil, 'invalid_detail'
		end
	end
	return data
end
