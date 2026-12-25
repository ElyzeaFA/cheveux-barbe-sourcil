-- =====================================================================
--  ELYZEA TRAFIC · placement libre d'un poste (prévisualisation fantôme)
--  Viser le sol : l'objet suit. Molette = tourner, Maj + molette = tourner vite,
--  clic gauche / Entrée = poser, clic droit / Retour = annuler.
--  La boucle par image ne tourne QUE pendant le placement.
-- =====================================================================
local placing = false

local function rotToDir(rot)
    local z, x = math.rad(rot.z), math.rad(rot.x)
    local c = math.abs(math.cos(x))
    return vector3(-math.sin(z) * c, math.cos(z) * c, math.sin(x))
end

-- Point visé par la caméra (sol ou surface), 10 m max
local function aimPoint(ignore)
    local cam = GetGameplayCamCoord()
    local dir = rotToDir(GetGameplayCamRot(2))
    local to = cam + dir * 12.0
    local h = StartExpensiveSynchronousShapeTestLosProbe(cam.x, cam.y, cam.z, to.x, to.y, to.z, 1 + 16, ignore, 4)
    local _, hit, pos = GetShapeTestResult(h)
    if hit == 1 then return pos end
    return nil
end

local function help(text)
    BeginTextCommandDisplayHelp('STRING')
    AddTextComponentSubstringPlayerName(text)
    EndTextCommandDisplayHelp(0, false, false, -1)
end

function TC.Place(ty)
    if placing then return end
    local def = Stations.Types[ty]
    if not def then return end
    local hash = TC.LoadModel(def.model)
    if not hash then return Bridge.Notify('Modèle introuvable : ' .. def.model, 'error') end
    placing = true
    local ped = PlayerPedId()
    local ghost = CreateObjectNoOffset(hash, GetEntityCoords(ped), false, false, false)
    SetEntityAlpha(ghost, 170, false)
    SetEntityCollision(ghost, false, false)
    FreezeEntityPosition(ghost, true)
    SetEntityInvincible(ghost, true)
    local heading = GetEntityHeading(ped)
    local result = nil
    CreateThread(function()
        while placing do
            Wait(0)
            DisableControlAction(0, 24, true)   -- attaquer
            DisableControlAction(0, 25, true)   -- viser
            DisableControlAction(0, 14, true)   -- molette
            DisableControlAction(0, 15, true)
            DisableControlAction(0, 16, true)
            DisableControlAction(0, 17, true)
            DisableControlAction(0, 37, true)   -- roue des armes
            DisableControlAction(0, 140, true)
            DisableControlAction(0, 141, true)
            DisableControlAction(0, 142, true)
            local pos = aimPoint(ghost)
            local me = GetEntityCoords(ped)
            local ok = pos ~= nil and #(pos - me) <= Config.Placement.maxDistance
            if pos then
                SetEntityCoordsNoOffset(ghost, pos.x, pos.y, pos.z, false, false, false)
                SetEntityHeading(ghost, heading)
                PlaceObjectOnGroundProperly(ghost)
                -- vert = possible, rouge = trop loin
                local c = GetEntityCoords(ghost)
                DrawMarker(25, c.x, c.y, c.z + 0.02, 0.0, 0.0, 0.0, 0.0, 0.0, 0.0, 1.0, 1.0, 1.0,
                    ok and 60 or 230, ok and 220 or 60, 80, 120, false, false, 2, false, nil, nil, false)
            end
            local step = IsControlPressed(0, 21) and 15.0 or 5.0
            if IsDisabledControlJustPressed(0, 14) or IsDisabledControlJustPressed(0, 16) then heading = (heading - step) % 360.0 end
            if IsDisabledControlJustPressed(0, 15) or IsDisabledControlJustPressed(0, 17) then heading = (heading + step) % 360.0 end
            help(('~INPUT_ATTACK~ Poser %s~n~~INPUT_AIM~ Annuler~n~Molette : tourner (Maj = vite)'):format(def.label))
            if (IsDisabledControlJustPressed(0, 24) or IsControlJustPressed(0, 191)) and ok then
                local c = GetEntityCoords(ghost)
                result = { x = c.x, y = c.y, z = c.z, h = heading }
                placing = false
            elseif IsDisabledControlJustPressed(0, 25) or IsControlJustPressed(0, 194) then
                placing = false
            end
        end
        DeleteEntity(ghost)
        SetModelAsNoLongerNeeded(hash)
        if result then
            TC.Do('station:place', ty, result.x, result.y, result.z, result.h)
        else
            Bridge.Notify('Placement annulé.', 'inform')
        end
    end)
end

RegisterNetEvent('trafic:startPlacement', function(ty) TC.Place(ty) end)
