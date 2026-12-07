-- 
-- Please see the license.html file included with this distribution for 
-- attribution and copyright information.
--

local _fnOrigRest;

function onInit()
	GameManager.setFunction("onActorGetHealthStatus", getWoundPercent);
	ActorManager35E.getWoundPercent = ActorManagerKel.getWoundPercent;
	
	_fnOrigRest = GameManager.getFunction("onActorRest");
	GameManager.setFunction("onActorRest", rest);

	EffectManager.setConditionalCheck("NODEX", onNoDexTagCheck);
end

-- NOTE: Always default to using CT node as primary to make sure 
--		that all bars and statuses are synchronized in combat tracker
--		(Cross-link network updates between PC and CT fields can occur in either order, 
--		depending on where the scripts or end user updates.)
-- NOTE 2: We can not use default effect checking in this function; 
-- 		as it will cause endless loop with conditionals that check health

-- KEL adding variable for unconscious treatment etc. (yeah, I know that it has a typo.. :P), measuring whether damage is nonlethal.
function getWoundPercent(rActor, bNonLethalUncons)
	local nHP = GameManager.getRecordFieldValueLinked(rActor, "hptotal", 0);
	local nTemp = GameManager.getRecordFieldValueLinked(rActor, "hptemp", 0);
	local nWounds = GameManager.getRecordFieldValueLinked(rActor, "wounds", 0);
	local nInjury = GameManager.getRecordFieldValueLinked(rActor, "injury", 0);
	
	local nPercentLethal = 0;
	local nPercentNonlethal = 0;
	if nHP > 0 then
		nPercentLethal = (nWounds + nInjury) / nHP;
		nPercentNonlethal = (nWounds + nInjury) / (nHP + nTemp);
	end
	
	-- KEL Adding overlays
	local sStatus;
	local bDiesAtZero = false;
	if ActorCommonManager.isCreatureTypeDnD(rActor, "construct,undead,swarm") then
		bDiesAtZero = true;
	end
	if bDiesAtZero and nPercentLethal >= 1 then
		sStatus = ActorHealthManager.STATUS_DEAD;
		TokenManagerKel.setDeathOverlay(nodeCT, 1);
	elseif nPercentLethal > 1 and not bNonLethalUncons then
		local nDying = GameSystem.getDeathThreshold(rActor);
		
		if ((nWounds + nInjury) - nHP) < nDying then
			sStatus = ActorHealthManager.STATUS_DYING;
			-- KEL adding a boolean to treat NOTE 2
			if EffectManager.hasText(rActor, "Stable", { bSkipConditionals = true, }) then
				TokenManagerKel.setDeathOverlay(nodeCT, 3);
			else
				TokenManagerKel.setDeathOverlay(nodeCT, 2);
			end
		else
			sStatus = ActorHealthManager.STATUS_DEAD;
			TokenManagerKel.setDeathOverlay(nodeCT, 1);
		end
	-- KEL Adding unconscious/stable effect such that stabilization will not be triggered (and removing for dying)
	elseif nPercentNonlethal >= 1 and bNonLethalUncons then
		sStatus = ActorHealthManager.STATUS_UNCONSCIOUS;
		TokenManagerKel.setDeathOverlay(nodeCT, 9);
		applyStableEffect(rActor);
	elseif nPercentLethal == 1 then
		sStatus = ActorHealthManager.STATUS_DISABLED;
		TokenManagerKel.setDeathOverlay(nodeCT, 8);
	-- KEL we keep the following structure instead of replacing with ActorHealthManager.getDefaultStatusFromWoundPercent; maybe replace the value of the deathNode with the status string, then this code could be more elegant. Our approach however is a biiiiit better since it has one less if-clause (and a number for deathNode may be better in sense of bytes)
	elseif nPercentNonlethal > 0 then
		local bDetailedStatus = OptionsManager.isOption("WNDC", "detailed");
	
		if bDetailedStatus then
			if nPercentNonlethal >= .75 then
				sStatus = ActorHealthManager.STATUS_CRITICAL;
				TokenManagerKel.setDeathOverlay(nodeCT, 4);
			elseif nPercentNonlethal >= .5 then
				sStatus = ActorHealthManager.STATUS_HEAVY;
				TokenManagerKel.setDeathOverlay(nodeCT, 5);
			elseif nPercentNonlethal >= .25 then
				sStatus = ActorHealthManager.STATUS_MODERATE;
				TokenManagerKel.setDeathOverlay(nodeCT, 6);
			else
				sStatus = ActorHealthManager.STATUS_LIGHT;
				TokenManagerKel.setDeathOverlay(nodeCT, 7);
			end
		else
			if nPercentNonlethal >= .5 then
				sStatus = ActorHealthManager.STATUS_SIMPLE_HEAVY;
				TokenManagerKel.setDeathOverlay(nodeCT, 5);
			else
				sStatus = ActorHealthManager.STATUS_SIMPLE_WOUNDED;
				TokenManagerKel.setDeathOverlay(nodeCT, 7);
			end
		end
	else
		sStatus = ActorHealthManager.STATUS_HEALTHY;
		TokenManagerKel.setDeathOverlay(nodeCT, 0);
	end
	
	return nPercentNonlethal, sStatus, nPercentLethal;
end
-- END
-- KEL Remark: getPCSheetWoundColor is thus also adjusted for StrainInjury; but colour can't be always correct because of lack of bNonLethalUncons (see function above; needed for incoming damage stuff and applying stable effect etc.)

--
--	REST
--

function rest(rActor, sRestType)
	if not _fnOrigRest(rActor, sRestType) then
		return false;
	end

	if sRestType == "short" then
		SpellManagerKel.resetShortSpells(rActor);
	end
	return true;
end

--
--	MISC
--

function onNoDexTagCheck(rActor, _, tCheckData, tEffectData)
	for _,s in ipairs(DataCommonKel.tnodex) do
		local tData = {
			rTarget = tCheckData and tCheckData.rCondTarget,
			tEffectsIgnore = UtilityManager.copyDeep(tCheckData.tEffectsIgnore) or {};
			bIgnoreExpire = true,
			tParent = tCheckData,
		};
		table.insert(tData.tEffectsIgnore, tEffectData.node);
		if EffectManager.hasText(rActor, s, tData) then
			return true;
		end
	end
	return false;
end

-- BMOS's feat search etc., see also CharManager hasFeat and hasTrait
-- function hasSpecialAbility(rActor, sSearchStringIni, bFeat, bTrait, bSpecialAbility)
	-- if not rActor or not sSearchStringIni then
		-- return false;
	-- end
	-- local nodeActor = rActor.sCreatureNode;

	-- local sSearchString = string.lower(sSearchStringIni);
	-- local sSearchString = string.gsub(sSearchString, '%-', '%%%-');
	-- -- local sSearchString = StringManager.trim(sSearchStringIni:lower());
	-- if ActorManager.isPC(nodeActor) then
		-- if bFeat then
			-- for _,vNode in ipairs(DB.getChildList(nodeActor .. '.featlist')) do
				-- local sFeatName = StringManager.trim(DB.getValue(vNode, 'name', ''):lower());
				-- if sFeatName and string.match(sFeatName, sSearchString) then
					-- return true;
				-- end
			-- end
		-- end
		-- if bTrait then
			-- for _,vNode in ipairs(DB.getChildList(nodeActor .. '.traitlist')) do
				-- local sTraitName = StringManager.trim(DB.getValue(vNode, 'name', ''):lower());
				-- if sTraitName and string.match(sTraitName, sSearchString) then
					-- return true;
				-- end
			-- end
		-- end
		-- if bSpecialAbility then
			-- for _,vNode in ipairs(DB.getChildList(nodeActor .. '.specialabilitylist')) do
				-- local sSpecialAbilityName = StringManager.trim(DB.getValue(vNode, 'name', ''):lower());
				-- if sSpecialAbilityName and string.match(sSpecialAbilityName, sSearchString) then
					-- return true;
				-- end
			-- end
		-- end
	-- else
		-- local sSpecialQualities = string.lower(DB.getValue(nodeActor .. '.specialqualities', ''));
		-- local sSpecAtks = string.lower(DB.getValue(nodeActor .. '.specialattacks', ''));
		-- local sFeats = string.lower(DB.getValue(nodeActor .. '.feats', ''));

		-- if bFeat and string.find(sFeats, sSearchString) then
			-- return true;
		-- elseif bSpecialAbility and (string.find(sSpecAtks, sSearchString) or string.find(sSpecialQualities, sSearchString)) then
			-- return true;
		-- end
	-- end
	
	-- return false;
-- end
-- END