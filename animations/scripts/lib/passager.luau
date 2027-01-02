--!strict
-- Gestes de passager : assis ailleurs qu'au volant, le menu propose les gestes que le jeu a faits pour quelqu'un d'assis en voiture.
-- Joués par-dessus la pose assise : le personnage reste à sa place. Noms des animations : liste de ViceHook, tirée des fichiers du jeu.
local Passager = {}

local AUCUN = string.rep("\0", 16)
local function appel(nom: string, sig: string, ...: any): (boolean, any)
    return pcall(vise.native.call, nom, sig, ...)
end
local function log(m: string)
    vise.log("animations: passager : " .. m)
end

local H = "gameplay@gestures@amb@male@common@silent@sitting@in_vehicle@lt"
local F = "gameplay@gestures@amb@female@common@silent@sitting@in_vehicle@lt"
local T = "gameplay@gestures@common@gender@silent@sitting@in_vehicle@lt"
local C = "gameplay@gestures@common@in_vehicle@ps"
export type Geste = { nom: string, h: { string }, f: { string } }
Passager.HUMEUR = {
    { nom = "Cheer", h = { T, "m_pos_cheer_frontmid_lr_001" }, f = { F, "f_pos_cheer_frontmid_lr_001" } },
    { nom = "Hurry up", h = { H, "m_hurryup_frontmid_lr_001" }, f = { F, "f_hurryup_frontmid_lr_001" } },
    { nom = "Hide your face", h = { H, "m_scar_touchface_fronthigh_lr_001" }, f = { F, "f_scar_coverface_fronthigh_lr_001" } },
    { nom = "Look around", h = { H, "m_surprised_lookaround_lr_001" }, f = { F, "f_cur_lookaround_frontmid_lr_001" } },
    { nom = "Stretch your neck", h = { T, "aggressive_neckstretch_lr_001" }, f = { T, "aggressive_neckstretch_lr_001" } },
} :: { Geste }
Passager.SIGNES = {
    { nom = "Wave", h = { T, "greet_far_fronthigh_r_001" }, f = { T, "greet_far_fronthigh_r_003" } },
    { nom = "Look at the driver", h = { C, "look_at_driver_long_01" }, f = { C, "look_at_driver_long_01" } },
    { nom = "Shrug", h = { H, "m_neg_shrug_sidelow_lr_001" }, f = { F, "f_con_shrug_sidemid_lr_001" } },
    { nom = "Mock", h = { T, "insult_jerk_frontmid_r_001" }, f = { T, "insult_kissbird_r_001" } },
    { nom = "Middle finger", h = { H, "shov_ang_midfinger_frontmid_r_002" }, f = { F, "sr_ang_midfinger_frontmid_lr_001" } },
} :: { Geste }

-- Assis dans un véhicule, mais pas au volant.
function Passager.assis(ped: string): boolean
    local okd, dedans = appel("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", ped, false, false, false)
    if not okd or dedans ~= true then
        return false
    end
    local okv, v = appel("PED::GET_VEHICLE_PED_IS_USING", "h,b->h", ped, false)
    if not okv or type(v) ~= "string" or v == AUCUN then
        return false
    end
    local okc, conducteur = appel("VEHICLE::GET_PED_IN_VEHICLE_SEAT", "h,i32->h", v, -1)
    return okc and type(conducteur) == "string" and conducteur ~= ped
end

local attendu: { dico: number, clip: number, nom: string, t: number }? = nil
local charge: number? = nil
function Passager.demander(g: Geste, femme: boolean)
    local c = if femme then g.f else g.h
    local dico = vise.joaat(c[1])
    if charge ~= nil and charge ~= dico then
        appel("STREAMING::REMOVE_ANIM_DICT", "u32->", charge)
    end
    charge = dico
    appel("STREAMING::REQUEST_ANIM_DICT", "u32->", dico)
    attendu = { dico = dico, clip = vise.joaat(c[2]), nom = g.nom, t = 0 }
end

function Passager.suivre(dt: number, ped: string)
    local a = attendu
    if a == nil then
        return
    end
    a.t += dt
    if not Passager.assis(ped) then
        attendu = nil
        return
    end
    local ok, pret = appel("STREAMING::HAS_ANIM_DICT_LOADED", "u32->b", a.dico)
    if not (ok and pret == true) then
        if a.t > 3 then
            attendu = nil
            log("« " .. a.nom .. " » : animation non chargée par le jeu")
        end
        return
    end
    attendu = nil
    local b = buffer.create(0x90)
    buffer.writeu32(b, 0x08, a.dico)
    buffer.writeu32(b, 0x0C, a.clip)
    buffer.writef32(b, 0x14, 1.0)
    buffer.writef32(b, 0x18, 1.0)
    buffer.writef32(b, 0x20, 0.25) -- fondus d'entrée et de sortie
    buffer.writef32(b, 0x24, 0.25)
    buffer.writei32(b, 0x28, -1)
    buffer.writeu32(b, 0x38, 32) -- par-dessus ce que la personne fait déjà (comme le geste de Grapple Throw)
    buffer.writeu32(b, 0x40, 1)
    buffer.writef32(b, 0x50, -1.0)
    local okj, err = appel("TASK::PLAY_ENTITY_SCRIPTED_ANIM", "h,buf->", ped, b)
    log(if okj then "« " .. a.nom .. " »" else "« " .. a.nom .. " » refusé : " .. tostring(err))
end

function Passager.ranger()
    attendu = nil
    if charge ~= nil then
        appel("STREAMING::REMOVE_ANIM_DICT", "u32->", charge)
        charge = nil
    end
end

return Passager
