--!strict
-- Animations : Rond + croix gauche (B + croix gauche ; au clavier, voir lib/animations_keys.luau), à pied, ouvre la liste native du jeu (celle d'un frigo ou d'un placard) avec les poses
-- choisies, rangées par catégorie. A / Croix joue la pose, B / Rond revient en arrière
-- ou ferme. On sort d'une pose en bougeant (stick gauche, ZQSD/WASD ou flèches).
--
-- Les poses sont des « scénarios » du jeu, lancés avec leur entrée (s'asseoir, s'allonger…) quand
-- le jeu en a une. Codes et noms d'origine : catalogue de Kerosene (MIT, ACDevkit et contributeurs,
-- github.com/ACDevkit/Kerosene), tiré des fichiers de scénarios du jeu.
-- Script VISE (Luau). GPL-3.0-or-later.

local ListMenu = require("list_menu_helpers")
local Textes = require("textes_menu")
local Duo = require("duo")
local Passager = require("passager")
local Sport = require("sport")

local function log(m: string)
    vise.log("animations: " .. m)
end

local function appel(nom: string, sig: string, ...: any): (boolean, ...any)
    return pcall(vise.native.call, nom, sig, ...)
end

local AUCUN = string.rep("\0", 16)

-- Raccourci clavier, choisi par le joueur dans lib/animations_keys.luau. Fichier abîmé ou nom inconnu : Ctrl + flèche gauche.
local TOUCHES: { [string]: number } = {
    CTRL = 0x11, SHIFT = 0x10, ALT = 0x12, TAB = 0x09, SPACE = 0x20, ENTER = 0x0D, BACKSPACE = 0x08, CAPSLOCK = 0x14,
    LEFT = 0x25, UP = 0x26, RIGHT = 0x27, DOWN = 0x28,
    INSERT = 0x2D, DELETE = 0x2E, HOME = 0x24, END = 0x23, PAGEUP = 0x21, PAGEDOWN = 0x22,
}
for i = 0, 9 do
    TOUCHES[tostring(i)] = 0x30 + i
    TOUCHES["NUM" .. i] = 0x60 + i
end
for i = 0, 25 do
    TOUCHES[string.char(65 + i)] = 0x41 + i
end
for i = 1, 12 do
    TOUCHES["F" .. i] = 0x6F + i
end
local VK_TENIR: number?, VK_APPUYER = 0x11, 0x25
do
    local lu, choix = pcall(function(): any
        return (require :: any)("animations_keys")
    end)
    local tenir, appuyer = "CTRL", "LEFT"
    if lu and type(choix) == "table" then
        local function nom(v: any): string
            return (string.gsub(string.upper(tostring(if v == nil then "" else v)), "[%s_]", ""))
        end
        local a, b = nom(choix.HOLD), nom(choix.PRESS)
        if TOUCHES[b] ~= nil and (a == "" or TOUCHES[a] ~= nil) and a ~= b then
            tenir, appuyer = a, b
        else
            log(string.format("keyboard shortcut not understood (HOLD = %s, PRESS = %s): using CTRL + LEFT", a, b))
        end
    else
        log("animations_keys.luau cannot be read: using CTRL + LEFT")
    end
    VK_TENIR, VK_APPUYER = TOUCHES[tenir], TOUCHES[appuyer]
    log("keyboard shortcut: " .. (if tenir ~= "" then tenir .. " + " else "") .. appuyer)
end
-- Déplacement au clavier (AZERTY et QWERTY) : Z Q S D W A et les flèches.
local VK_BOUGER = { 0x5A, 0x51, 0x53, 0x44, 0x57, 0x41, 0x25, 0x26, 0x27, 0x28 }
local SEUIL_STICK = 0.5

-- homme / dame : le jeu n'a cette animation que pour un homme / une femme (ligne masquée pour l'autre) ;
-- femme : autre code à utiliser quand le personnage est une femme.
type Pose = { nom: string, code: number, proche: string?, homme: boolean?, dame: boolean?, femme: number?, sport: string?, duree: number? }
-- sport : tenue `duree` secondes (60 sinon), la pose compte comme une séance de cette sorte (lib/sport.luau).
type Categorie = { nom: string, poses: { Pose }, direct: Pose?, duo: boolean?, passager: { Passager.Geste }? }

-- Ordre et noms du menu (le jeu affiche les lignes en capitales).
local CATEGORIES: { Categorie } = {
    -- Seulement assis sur un siège de passager (lib/passager.luau) ; les autres catégories n'apparaissent alors pas.
    { nom = "Mood", poses = {}, passager = Passager.HUMEUR },
    { nom = "Signs", poses = {}, passager = Passager.SIGNES },
    -- Seulement quand Jason et Lucia sont ensemble (lib/duo.luau).
    { nom = "Together", poses = {}, duo = true },
    { nom = "Sit", poses = {
        { nom = "Sit on ground", code = 0x889397D6 }, -- version « Jason » (entrée depuis debout)
        { nom = "Meditate", code = 0x49A7A885 },
    } },
    { nom = "Lie down", poses = {
        { nom = "Lie on back", code = 0xC244946D },
        { nom = "Lie on side", code = 0x6F797360 },
        { nom = "Sunbathe", code = 0xB8843E57 },
        { nom = "Read a book", code = 0x35BCF519 },
    } },
    { nom = "Dance", poses = {
        { nom = "Hip-hop", code = 0x2D4B22B4 },
        { nom = "Latin", code = 0x562CB17D },
        { nom = "Rock", code = 0x6BDDE801 },
        { nom = "Techno", code = 0xB99AA242 },
        { nom = "Twerk", code = 0xF9532E23, dame = true },
    } },
    { nom = "Workout", poses = {
        { nom = "Sit-ups", code = 0x30CF8238, sport = "strength" },
        { nom = "Bicycle crunches", code = 0xCA0D442A, homme = true, sport = "strength" },
        { nom = "Hip thrusts", code = 0x3E3AA593, dame = true, sport = "strength" },
        { nom = "Burpees", code = 0x281E9F1E, homme = true, sport = "cardio" },
        { nom = "Stretch", code = 0xD9FB3C93, femme = 0x65591ABB, sport = "cardio", duree = 90 },
    } },
    { nom = "Activities", poses = {
        { nom = "Cheer", code = 0x739EC644 },
        { nom = "Pee", code = 0xA1FE7ED0, homme = true },
        { nom = "Read a magazine", code = 0x45252D74 },
        { nom = "Take notes", code = 0x34609DAC },
        { nom = "Sweep", code = 0x359B2A4B, homme = true },
    } },
    -- Ligne directe (sans sous-menu) : le personnage va au point de scénario libre le plus proche
    -- (banc, chaise, mur, rambarde…) et l'utilise comme un passant. Le jeu choisit le point.
    { nom = "Nearby spot", poses = {}, direct = { nom = "Nearby spot", code = 0, proche = "any" } },
}

local function joueur(): string?
    local ok, ped = appel("PLAYER::PLAYER_PED_ID", "->h")
    if ok and type(ped) == "string" and ped ~= AUCUN then
        return ped
    end
    return nil
end

local function est_femme(ped: string?): boolean
    if ped == nil then
        return false
    end
    local ok, homme = appel("PED::IS_PED_MALE", "h->b", ped)
    return ok and homme == false
end

local function a_pied(ped: string): boolean
    local ok, dedans = appel("PED::IS_PED_IN_ANY_VEHICLE", "h,b,b,b->b", ped, false, false, false)
    return ok and dedans == false
end

local function bouge(): boolean
    if math.abs(vise.input.pad_axis("LX")) > SEUIL_STICK or math.abs(vise.input.pad_axis("LY")) > SEUIL_STICK then
        return true
    end
    for _, vk in VK_BOUGER do
        if vise.input.is_key_down(vk) then
            return true
        end
    end
    return false
end

-- Un menu du jeu a-t-il la main ? Pause, téléphone, commerce : Rond y sert à revenir en arrière.
local BARRES, SIGNE_1, SIGNE_2 = 0x1474DFAC0, 0x1461C25E0, 0x1461CB9B0 -- barres du jeu (comme besoins.luau et Prone Restored)
local function commerce(): boolean
    local ok, r = pcall(function(): boolean
        local b = vise.memory.read(BARRES, 0x386)
        return b ~= nil and buffer.readu32(b, 0) == SIGNE_1 % 4294967296 and buffer.readu32(b, 4) == 1
            and buffer.readu32(b, 8) == SIGNE_2 % 4294967296 and buffer.readu32(b, 12) == 1 and buffer.readu8(b, 0x385) ~= 0
    end)
    return ok and r == true
end
local function menu_du_jeu(ped: string): boolean
    local _, pause = appel("MISC::_GET_PAUSE_STATE_FLAGS", "->b")
    local _, effet = appel("0x651F95D81107C58A", "u32->b", 0xF4089660) -- effet d'écran des menus de pause
    local _, telephone = appel("0x7D0DA88AD501AD08", "h,b->b", ped, false)
    local _, echelle = appel("0x4972AD4AA69BCBDB", "h->b", ped)
    return pause == true or effet == true or telephone == true or echelle == true or commerce()
end

local function vitesse(ped: string): number
    local ok, v = appel("ENTITY::GET_ENTITY_SPEED", "h->f32", ped)
    return if ok and type(v) == "number" then v else 0
end

-- État
local niveau: string = "ferme" -- "ferme", "categories", "poses" ou "attente"
local derniere_categorie = 1 -- numéro dans CATEGORIES
local categories_affichees: { number } = {} -- lignes du menu -> numéros dans CATEGORIES
local pad_note = false
local ACCROUPIR = vise.joaat("INPUT_DUCK")
local gauche_avant = false
local bloque = 0 -- images pendant lesquelles « s'accroupir » reste caché au jeu, après Rond + croix gauche
local depuis_liste = 9.0 -- s depuis que la liste est fermée : le Rond qui la ferme ne la rouvre pas
local pose: Pose? = nil
local pose_chrono = 0.0
local duo_chrono = 0.0

-- Le jeu garde en cache le texte d'une étiquette : chaque niveau prend donc ses propres étiquettes,
-- et on attend quelques images entre la fermeture d'une liste et l'ouverture de la suivante.
-- Étiquettes choisies hors de celles que motels.luau remplace (Defuse, Threaten, Intimidate…),
-- sauf la 5e ligne des poses, rarement affichée en même temps.
local POOL_CATEGORIES = { "INTERACT_LOOT", "INTERACT_ROB", "INTERACT_INSPECT", "INTERACT_SEARCH", "INTERACT_SELL", "INTERACT_THREATEN", "INTERACT_INTIMIDATE" }
local POOL_POSES = { "INTERACT_GIVE", "INTERACT_HELP", "INTERACT_BUY", "INTERACT_DRINK", "INTERACT_DEFUSE" }
local ATTENTE_LISTE = 0.0 -- s (ouverture à l'image suivante)
local a_ouvrir: number? = nil -- 0 = catégories, sinon numéro de catégorie
local attente = 0.0

-- La liste s'accroche à un point du décor, comme celle d'un frigo : juste à droite du personnage, à hauteur d'épaule.
-- Position illisible : liste au milieu de l'écran, comme avant.
local A_DROITE = 0.28 -- m
local EN_HAUT = 0.60 -- m au-dessus du bassin
local function options_liste(ligne: number?): any
    local o: any = { highlight = ligne }
    local ped = joueur()
    if ped == nil then
        return o
    end
    local ok, x, y, z = appel("ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
    local okc, cx, cy = appel("CAMERA::GET_GAMEPLAY_CAM_COORD", "->v3")
    if ok and okc and type(x) == "number" and type(y) == "number" and type(z) == "number" and type(cx) == "number" and type(cy) == "number" then
        local dx, dy = x - cx, y - cy
        local d = math.sqrt(dx * dx + dy * dy)
        if d > 0.5 then -- pas en vue à la première personne
            o.x, o.y, o.z = x + dy / d * A_DROITE, y - dx / d * A_DROITE, z + EN_HAUT
        end
    end
    return o
end

local function ouvrir_categories()
    ListMenu.LABEL_POOL = POOL_CATEGORIES
    local lignes = {}
    local ped = joueur()
    local ensemble, raison = false, ""
    if ped ~= nil then
        local autre, r = Duo.partenaire(ped)
        ensemble, raison = autre ~= nil, r
    end
    categories_affichees = {}
    local assis = false -- 2/1/2027 : pas d'animations en voiture
    for i, c in CATEGORIES do
        if (c.passager ~= nil) == assis and (ensemble or not c.duo) then
            table.insert(categories_affichees, i)
            table.insert(lignes, Textes.ligne(c.nom))
        end
    end
    local ok, err = ListMenu.open(lignes, options_liste(table.find(categories_affichees, derniere_categorie) or 1))
    if ok then
        niveau = "categories"
        log("menu ouvert (à deux : " .. raison .. ")")
    else
        log("liste refusée : " .. tostring(err))
        niveau = "ferme"
    end
end

local sous_menu = 0 -- catégorie du sous-menu ouvert
local poses_affichees: { Pose } = {} -- les lignes du sous-menu ouvert, dans l'ordre

local function ouvrir_poses(i: number)
    ListMenu.LABEL_POOL = POOL_POSES
    derniere_categorie, sous_menu = i, i
    local lignes = {}
    local femme = est_femme(joueur())
    poses_affichees = {}
    if CATEGORIES[i].duo then
        for _, d in Duo.POSES do
            table.insert(lignes, Textes.ligne(d.nom))
        end
    end
    for _, g in CATEGORIES[i].passager or {} do
        table.insert(lignes, Textes.ligne(g.nom))
    end
    for _, p in CATEGORIES[i].poses do
        if not ((femme and p.homme) or (not femme and p.dame)) then
            table.insert(poses_affichees, p)
            table.insert(lignes, Textes.ligne(p.nom))
        end
    end
    local ok, err = ListMenu.open(lignes, options_liste(1))
    if ok then
        log("sous-menu « " .. CATEGORIES[i].nom .. " » ouvert")
        niveau = "poses"
    else
        log("liste refusée : " .. tostring(err))
        niveau = "ferme"
    end
end

local function fermer()
    if ListMenu.is_open() then
        ListMenu.close()
    end
    niveau = "ferme"
end

local RAYON_PROCHE = 5.0 -- m


local function jouer(ped: string, p: Pose)
    -- Comme Kerosene : on efface la tâche en cours, puis le scénario sur place avec son entrée.
    appel("TASK::CLEAR_PED_TASKS", "h,b->", ped, true)
    local ok, err
    if p.proche ~= nil then
        -- Le personnage marche jusqu'au point de scénario le plus proche (5 m) et l'utilise,
        -- comme les passants. Le jeu choisit le point : banc, chaise, mur, rambarde…
        local ok_p, x, y, z = appel("ENTITY::GET_ENTITY_COORDS", "h,b->v3", ped, true)
        if not ok_p or type(x) ~= "number" then
            log("position illisible")
            return
        end
        ok, err = appel("TASK::TASK_USE_NEAREST_SCENARIO_TO_COORD", "h,v3,f32,i32,b,b,b,b->",
            ped, x, y, z, RAYON_PROCHE, -1, true, false, false, false)
        log(string.format("point le plus proche demandé autour de %.1f %.1f %.1f (rayon %.0f m)", x, y, z, RAYON_PROCHE))
    else
        local code = if p.femme ~= nil and est_femme(ped) then p.femme else p.code
        ok, err = appel("TASK::TASK_START_SCENARIO_IN_PLACE_HASH", "h,u32,i32,b,u32,f32,b->",
            ped, code, -1, true, 0, -1.0, false)
    end
    if not ok then
        log("le jeu a refusé « " .. p.nom .. " » : " .. tostring(err))
        return
    end
    pose, pose_chrono = p, 0
    Sport.commencer()
    log("joue « " .. p.nom .. " »")
    -- Uriner en public est une infraction pour le mod Police (s'il est chargé).
    if p.nom == "Pee" and vise.exports.has("police.infraction") then
        pcall(vise.exports.call, "police.infraction", "pee")
    end
end

if type(vise.on_unload) == "function" then
    pcall(vise.on_unload, function()
        pcall(ListMenu.close)
        local ped = joueur()
        if ped ~= nil then
            pcall(Duo.arreter, ped, "script rechargé")
        end
        pcall(Passager.ranger)
        pcall(Textes.rendre)
    end)
end

-- Pour Infractions : la pose en cours (les passants réagissent tant que « Pee » dure).
vise.exports.provide("animations.pose", function(): string?
    return if pose ~= nil then pose.nom else nil
end)

log("prêt : Rond + croix gauche ouvre le menu des animations")

vise.on_tick(function(dt: number)
    local event, row = ListMenu.update()
    local ped = joueur()
    if ped == nil then
        return
    end

    -- Rond tenu, puis croix gauche, à pied et presque à l'arrêt : le menu. Rond seul reste au jeu (s'accroupir, « Rest »).
    local clavier = vise.input.is_key_down(VK_APPUYER)
    local rond = vise.input.pad_is_down("B") or (if VK_TENIR ~= nil then vise.input.is_key_down(VK_TENIR) else clavier)
    local gauche = vise.input.pad_is_down("DPAD_LEFT") or clavier
    depuis_liste = if niveau == "ferme" then depuis_liste + dt else 0
    if rond and gauche and not gauche_avant and depuis_liste > 0.4 and (a_pied(ped) and vitesse(ped) <= 3)
        and not menu_du_jeu(ped) then
        bloque = 10
        ouvrir_categories()
    end
    gauche_avant = gauche
    -- Sans la suite de l'appui, le jeu ne lance ni son repos, ni l'accroupissement au relâchement.
    if bloque > 0 then
        appel("PAD::DISABLE_CONTROL_ACTION", "i32,u32,b->", 0, ACCROUPIR, false)
        if not rond then
            bloque -= 1
        end
    end
    if not pad_note then
        pad_note = true
        log(string.format("manette : %s (%s, %s)", tostring(vise.input.pad_name()), vise.input.pad_type(),
            vise.input.pad_backend()))
    end

    -- Choix dans la liste.
    if event == "picked" and row ~= nil then
        if niveau == "categories" then
            local n = categories_affichees[row]
            local c = CATEGORIES[n]
            if c ~= nil and c.direct ~= nil then
                niveau = "ferme"
                derniere_categorie = n
                Duo.arreter(ped, "autre pose choisie")
                jouer(ped, c.direct)
            else
                niveau, a_ouvrir, attente = "attente", n, 0
            end
        elseif niveau == "poses" then
            local choix = poses_affichees[row]
            niveau = "ferme"
            local gestes = CATEGORIES[sous_menu].passager
            if gestes ~= nil then
                if gestes[row] ~= nil then
                    Passager.demander(gestes[row], est_femme(ped))
                end
            elseif CATEGORIES[sous_menu].duo then
                local d = Duo.POSES[row]
                if d ~= nil then
                    pose, duo_chrono = nil, 0
                    Duo.commencer(ped, d)
                end
            elseif choix ~= nil then
                Duo.arreter(ped, "autre pose choisie")
                jouer(ped, choix)
            end
        end
    elseif event == "back" then
        if niveau == "poses" then
            niveau, a_ouvrir, attente = "attente", 0, 0
        else
            niveau = "ferme"
        end
    end
    if niveau == "attente" then
        attente += dt
        if attente >= ATTENTE_LISTE then
            local cible = a_ouvrir
            a_ouvrir = nil
            if cible == 0 then
                ouvrir_categories()
            elseif cible ~= nil then
                ouvrir_poses(cible)
            else
                niveau = "ferme"
            end
        end
    elseif niveau ~= "ferme" and not ListMenu.is_open() then
        niveau = "ferme"
    end

    Passager.suivre(dt, ped)

    -- Pose à deux : bouger libère les deux.
    if Duo.active() then
        duo_chrono += dt
        if niveau == "ferme" and duo_chrono > 0.6 and bouge() then
            Duo.arreter(ped, "le joueur bouge")
        else
            Duo.suivre(dt, ped)
        end
    end

    -- Pose en cours : on en sort quand le joueur bouge (après un court délai, pour ne pas
    -- couper l'entrée si le stick était encore poussé au moment du choix).
    local p = pose
    if p == nil then
        return
    end
    pose_chrono += dt
    if p.sport ~= nil and pose_chrono > 2 and not menu_du_jeu(ped) and niveau == "ferme" then
        local ok, active = appel("PED::IS_PED_USING_ANY_SCENARIO", "h->b", ped)
        if ok and active == true then
            Sport.suivre(dt, p.sport, p.duree or 60, est_femme(ped))
        end
    end
    if niveau == "ferme" and pose_chrono > 0.6 and bouge() then
        -- Sortie normale du scénario (le personnage se relève), puis la tâche est relâchée sans
        -- être coupée net.
        appel("PED::SET_PED_SHOULD_PLAY_NORMAL_SCENARIO_EXIT", "h->", ped)
        appel("TASK::CLEAR_PED_TASKS", "h,b->", ped, false)
        log(string.format("sortie de « %s » après %.0f s", p.nom, pose_chrono))
        pose = nil
    end
end)
