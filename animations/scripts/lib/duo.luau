--!strict
-- Poses à deux (22/12) : Jason et Lucia ensemble. Le partenaire vient se placer (tâche du jeu), puis chacun joue
-- sa part : un scénario du jeu, ou les danses de couple du jeu (clips « jason_… » et « lucia_… » faits ensemble).
-- Noms des clips : liste de ViceHook, vérifiés dans la table du jeu. GPL-3.0-or-later.

local Duo = {}

-- droite / devant : place du partenaire par rapport au joueur (m) ; face : tourné vers lui, sinon même direction.
export type Pose = {
    nom: string, droite: number, devant: number, face: boolean,
    code: number?, code_autre: number?, -- scénarios (joueur, partenaire)
    danse: { jason: { dico: string, entree: string, boucle: string }, lucia: { dico: string, entree: string, boucle: string } }?,
}

local JASON = "gameplay@locomotion@male_character@jason@special@dance@"
local LUCIA = "gameplay@locomotion@female_character@lucia@special@dance@"
Duo.POSES = {
    { nom = "Dance together", droite = 0, devant = 1.0, face = true, danse = {
        jason = { dico = JASON .. "rock@relationship@with_lucia@style_a", entree = "0_intro_action", boucle = "0_loop_lf" },
        lucia = { dico = LUCIA .. "rock@relationship@with_jason@style_a", entree = "0_intro_action", boucle = "0_loop_lf" },
    } },
    { nom = "Dance close", droite = 0, devant = 1.0, face = true, danse = {
        jason = { dico = JASON .. "rock@relationship@with_lucia@hold_var_a", entree = "0_intro_action_a", boucle = "loop_a" },
        lucia = { dico = LUCIA .. "hiphop@relationship_hold@with_jason@style_a", entree = "0_intro_action", boucle = "0_loop_lf" },
    } },
    { nom = "Lie face to face", droite = -0.8, devant = 0, face = false, code = 0x6F797360, code_autre = 0x26BCB2F2 },
} :: { Pose }

local AUCUN = string.rep("\0", 16)
local CODE_JASON, CODE_LUCIA = 0x072B3FF4, 0xD058819F -- player_jason, player_lucia
local PORTEE = 5.0 -- m
local OS_BASSIN = vise.joaat("SKEL_Pelvis")

local function log(m: string)
    vise.log("animations: à deux : " .. m)
end

local function appel(nom: string, sig: string, ...: any): (boolean, ...any)
    return pcall(vise.native.call, nom, sig, ...)
end

local function vrai(nom: string, sig: string, ...: any): boolean
    local ok, n = appel(nom, sig, ...)
    return ok and n == true
end

local function position(p: string): (number?, number, number)
    local ok, x, y, z = appel("ENTITY::GET_ENTITY_COORDS", "h,b->v3", p, true)
    if ok and type(x) == "number" then
        return x, y, z
    end
    return nil, 0, 0
end

-- Personnage actuel d'un héros, demandé au jeu (comme Kerosene). 22/12 : les modèles notés avant étaient faux.
local function heros(code: number): string?
    local ok, fiche = appel("0xCFF4391AEED220A9", "u32->h", code) -- VI_GET_PERSISTENT_CHARACTER
    if not ok or type(fiche) ~= "string" or fiche == AUCUN then
        return nil
    end
    local ok2, p = appel("0x9351E011CE38F58E", "h->h", fiche) -- _GET_PERSCHAR_PED_INDEX
    return if ok2 and type(p) == "string" and p ~= AUCUN then p else nil
end

local function disponible(p: string): boolean
    return vrai("ENTITY::DOES_ENTITY_EXIST", "h->b", p) and not vrai("ENTITY::IS_ENTITY_DEAD", "h->b", p)
        and not vrai("PED::IS_PED_RAGDOLL", "h->b", p)
        and not vrai("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", p, false, false, false)
end

-- L'autre protagoniste, à moins de 5 m, debout et à pied ; sinon nil et la raison.
function Duo.partenaire(ped: string): (string?, string)
    local jason, lucia = heros(CODE_JASON), heros(CODE_LUCIA)
    local autre = if ped == jason then lucia elseif ped == lucia then jason else nil
    if autre == nil then
        return nil, "l'autre héros n'est pas dans le monde"
    end
    local x, y = position(ped)
    local px, py = position(autre)
    if x == nil or px == nil then
        return nil, "position illisible"
    end
    local d = math.sqrt((px - x) ^ 2 + (py - y) ^ 2)
    if d > PORTEE then
        return nil, string.format("l'autre héros est à %.0f m", d)
    end
    if not disponible(autre) then
        return nil, "l'autre héros est à terre ou en véhicule"
    end
    return autre, "présent"
end

type Scene = { pose: Pose, autre: string, etape: string, t: number, dico: number, entree: { number }, boucle: { number }, note: boolean }
local scene: Scene? = nil

local function bits(v: number): number
    local b = buffer.create(4)
    buffer.writef32(b, 0, v)
    return buffer.readu32(b, 0)
end

local function jouer(p: string, dico: number, clip: number, boucle: boolean, fondu: number)
    local b = buffer.create(0x90)
    buffer.writeu32(b, 0x08, dico)
    buffer.writeu32(b, 0x0C, clip)
    buffer.writef32(b, 0x14, 1.0)
    buffer.writef32(b, 0x18, 1.0)
    buffer.writef32(b, 0x20, fondu)
    buffer.writef32(b, 0x24, 0)
    buffer.writei32(b, 0x28, -1)
    buffer.writeu32(b, 0x38, if boucle then 1 else 0)
    buffer.writef32(b, 0x50, -1.0) -- sinon le jeu ignore le fondu d'entrée
    local ok, err = appel("TASK::PLAY_ENTITY_SCRIPTED_ANIM", "h,buf->", p, b)
    if not ok then
        log("clip refusé : " .. tostring(err))
    end
end

-- La place voulue du partenaire, et son cap.
local function place(ped: string, pose: Pose): (number?, number, number)
    local x, y = position(ped)
    local ok, cap = appel("ENTITY::GET_ENTITY_HEADING", "h->f32", ped)
    if x == nil or not ok or type(cap) ~= "number" then
        return nil, 0, 0
    end
    local s, c = math.sin(cap), math.cos(cap) -- regard (-s, c), droite (c, s)
    return x - s * pose.devant + c * pose.droite, y + c * pose.devant + s * pose.droite,
        if pose.face then cap + math.pi else cap
end

local function liberer(ped: string, s: Scene)
    for _, p in { ped, s.autre } do
        if vrai("ENTITY::DOES_ENTITY_EXIST", "h->b", p) then
            appel("PED::SET_PED_SHOULD_PLAY_NORMAL_SCENARIO_EXIT", "h->", p)
            appel("TASK::CLEAR_PED_TASKS", "h,b->", p, false)
        end
    end
    appel("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", s.autre, false)
    if s.pose.danse ~= nil then
        appel("STREAMING::REMOVE_ANIM_DICT", "u32->", s.dico)
        appel("STREAMING::REMOVE_ANIM_DICT", "u32->", s.entree[3])
    end
    scene = nil
end

function Duo.active(): boolean
    return scene ~= nil
end

function Duo.arreter(ped: string, raison: string)
    local s = scene
    if s ~= nil then
        log(string.format("fin de « %s » : %s", s.pose.nom, raison))
        liberer(ped, s)
    end
end

function Duo.commencer(ped: string, pose: Pose)
    Duo.arreter(ped, "autre pose choisie")
    local autre, raison = Duo.partenaire(ped)
    if autre == nil then
        log(raison)
        return
    end
    local s: Scene = { pose = pose, autre = autre, etape = "vient", t = 0, dico = 0, entree = {}, boucle = {}, note = false }
    if pose.danse ~= nil then
        local _, homme = appel("PED::IS_PED_MALE", "h->b", ped)
        local d = if homme == false then pose.danse.lucia else pose.danse.jason
        local moi, lui = "jason_", "lucia_"
        if homme == false then
            moi, lui = lui, moi
        end
        -- Certaines danses rangent entrée et boucle dans deux dictionnaires (@intro, @loop), d'autres dans un seul.
        local deux = string.sub(d.dico, -7) == "style_a"
        s.dico = vise.joaat(d.dico .. (if deux then "@loop" else ""))
        s.entree = { vise.joaat(moi .. d.entree), vise.joaat(lui .. d.entree), vise.joaat(d.dico .. (if deux then "@intro" else "")) }
        s.boucle = { vise.joaat(moi .. d.boucle), vise.joaat(lui .. d.boucle) }
        appel("STREAMING::REQUEST_ANIM_DICT", "u32->", s.dico)
        appel("STREAMING::REQUEST_ANIM_DICT", "u32->", s.entree[3])
    end
    appel("PED::SET_BLOCKING_OF_NON_TEMPORARY_EVENTS", "h,b->", autre, true)
    -- Vers un point fixé au joueur ; le jeu s'arrête 0,5 m avant.
    appel("TASK::TASK_GO_STRAIGHT_TO_COORD_RELATIVE_TO_ENTITY", "h,h,u64,u64,f32,i32,b->", autre, ped,
        string.format("0x%08x%08x", bits(pose.devant), bits(pose.droite)), "0x0", 1.0, 6000, false)
    scene = s
    log("« " .. pose.nom .. " » : le partenaire vient")
end

local function etape(s: Scene, nom: string)
    s.etape, s.t = nom, 0
end

local function entree_finie(s: Scene, ped: string): boolean
    local ok, phase = appel("ENTITY::GET_ENTITY_ANIM_CURRENT_TIME", "h,u32,u32->f32", ped, s.entree[3], s.entree[1])
    if ok and type(phase) == "number" and phase >= 0.95 then
        return true
    end
    return s.t > 0.8 and not vrai("ENTITY::IS_ENTITY_PLAYING_ANIM", "h,u32,u32,i32->b", ped, s.entree[3], s.entree[1], 3)
end

function Duo.suivre(dt: number, ped: string)
    local s = scene
    if s == nil then
        return
    end
    s.t += dt
    if not disponible(s.autre) then
        Duo.arreter(ped, "partenaire indisponible")
        return
    end
    if vrai("PED::IS_PED_IN_COMBAT", "h,h->b", s.autre, AUCUN) then
        Duo.arreter(ped, "partenaire en combat")
        return
    end
    local x, y, cap = place(ped, s.pose)
    local ax, ay, az = position(s.autre)
    if x == nil or ax == nil then
        return
    end
    local ecart = math.sqrt((ax - x) ^ 2 + (ay - y) ^ 2)
    if s.etape == "vient" then
        if ecart <= 0.65 or s.t >= 6 then
            if ecart > 1.5 then
                Duo.arreter(ped, string.format("il n'est pas venu (%.1f m)", ecart))
                return
            end
            appel("TASK::CLEAR_PED_TASKS", "h,b->", s.autre, false)
            appel("TASK::TASK_TURN_PED_TO_FACE_COORD", "h,v3,i32->", s.autre, ax - math.sin(cap) * 5, ay + math.cos(cap) * 5, az, 1500)
            etape(s, "face")
        end
    elseif s.etape == "face" then
        local pret = true
        if s.pose.danse ~= nil then
            for _, d in { s.dico, s.entree[3] } do
                pret = pret and vrai("STREAMING::HAS_ANIM_DICT_LOADED", "u32->b", d)
            end
        end
        if s.t >= 3 and not pret then
            Duo.arreter(ped, "danse non chargée par le jeu")
            return
        end
        if s.t < 0.7 or not pret then
            return
        end
        -- Le dernier demi-mètre : posé juste, masqué par le début du mouvement.
        appel("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", "h,v3,b,b,b->", s.autre, x, y, az, false, false, false)
        appel("ENTITY::SET_ENTITY_HEADING", "h,f32->", s.autre, cap)
        log(string.format("« %s » commence (partenaire replacé de %.2f m)", s.pose.nom, ecart))
        if s.pose.danse ~= nil then
            jouer(ped, s.entree[3], s.entree[1], false, 0.3)
            jouer(s.autre, s.entree[3], s.entree[2], false, 0.3)
            etape(s, "entrée")
        else
            for _, e in { { ped, s.pose.code }, { s.autre, s.pose.code_autre } } do
                appel("TASK::CLEAR_PED_TASKS", "h,b->", e[1], true)
                appel("TASK::TASK_START_SCENARIO_IN_PLACE_HASH", "h,u32,i32,b,u32,f32,b->", e[1], e[2], -1, true, 0, -1.0, false)
            end
            etape(s, "tenue")
        end
    elseif s.etape == "entrée" then
        if entree_finie(s, ped) then
            log(string.format("entrée finie après %.1f s", s.t))
            jouer(ped, s.dico, s.boucle[1], true, 0.15)
            jouer(s.autre, s.dico, s.boucle[2], true, 0.15)
            etape(s, "tenue")
        end
    elseif not s.note and s.t >= 4 then
        s.note = true -- pour régler les distances d'après le jeu
        local tient = if s.pose.danse ~= nil
            then vrai("ENTITY::IS_ENTITY_PLAYING_ANIM", "h,u32,u32,i32->b", s.autre, s.dico, s.boucle[2], 3)
            else vrai("TASK::IS_PED_ACTIVE_IN_SCENARIO", "h->b", s.autre)
        local b: { number } = {}
        for _, p in { ped, s.autre } do
            local _, os = appel("ENTITY::GET_ENTITY_BONE_INDEX_BY_NAME", "h,u32->i32", p, OS_BASSIN)
            local _, bx, by = appel("ENTITY::GET_WORLD_POSITION_OF_ENTITY_BONE", "h,i32->v3", p, os)
            if type(bx) == "number" then
                table.insert(b, bx)
                table.insert(b, by)
            end
        end
        log(string.format("« %s » : le partenaire %s, bassins à %s m", s.pose.nom, if tient then "tient la pose" else "ne tient PAS la pose",
            if #b == 4 then string.format("%.2f", math.sqrt((b[1] - b[3]) ^ 2 + (b[2] - b[4]) ^ 2)) else "?"))
    end
end

return Duo
