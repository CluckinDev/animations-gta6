--!strict
-- Animations : croix gauche de la manette, à pied, ouvre la liste native du jeu (celle d'un frigo ou d'un placard) avec les poses
-- choisies, rangées par catégorie. A / Croix joue la pose, B / Rond revient en arrière
-- ou ferme, croix gauche ferme aussi. On sort d'une pose en bougeant (stick gauche, ZQSD/WASD ou flèches).
--
-- Les poses sont des « scénarios » du jeu, lancés avec leur entrée (s'asseoir, s'allonger…) quand
-- le jeu en a une. Codes et noms d'origine : catalogue de Kerosene (MIT, ACDevkit et contributeurs,
-- github.com/ACDevkit/Kerosene), tiré des fichiers de scénarios du jeu.
-- Script VISE (Luau). GPL-3.0-or-later.

local ListMenu = require("list_menu_helpers")
local Textes = require("textes_menu")
local Duo = require("duo")

local function log(m: string)
    vise.log("animations: " .. m)
end

local function appel(nom: string, sig: string, ...: any): (boolean, ...any)
    return pcall(vise.native.call, nom, sig, ...)
end

local AUCUN = string.rep("\0", 16)
-- Déplacement au clavier (AZERTY et QWERTY) : Z Q S D W A et les flèches.
local VK_BOUGER = { 0x5A, 0x51, 0x53, 0x44, 0x57, 0x41, 0x25, 0x26, 0x27, 0x28 }
local SEUIL_STICK = 0.5

-- homme / dame : le jeu n'a cette animation que pour un homme / une femme (ligne masquée pour l'autre) ;
-- femme : autre code à utiliser quand le personnage est une femme.
type Pose = { nom: string, code: number, proche: string?, homme: boolean?, dame: boolean?, femme: number? }
type Categorie = { nom: string, poses: { Pose }, direct: Pose?, duo: boolean? }

-- Ordre et noms du menu (le jeu affiche les lignes en capitales).
local CATEGORIES: { Categorie } = {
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
        { nom = "Sit-ups", code = 0x30CF8238 },
        { nom = "Bicycle crunches", code = 0xCA0D442A, homme = true },
        { nom = "Hip thrusts", code = 0x3E3AA593, dame = true },
        { nom = "Burpees", code = 0x281E9F1E, homme = true },
        { nom = "Stretch", code = 0xD9FB3C93, femme = 0x65591ABB },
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

-- Un menu du jeu est-il ouvert ? Le jeu n'a pas de fonction documentée pour ça : on combine
-- les signes qu'un menu prend la main (jeu en pause, contrôle du joueur retiré, actions de jeu
-- coupées) et on note dans le journal ce que chacun répond, pour garder le bon.
local function menu_du_jeu(): boolean
    -- Seul signe fiable trouvé : le jeu en pause. Les boutiques n'en donnent aucun (essais du 19/12 :
    -- caméra, contrôle du joueur, interaction, actions de menu répondent pareil dedans et dehors).
    local _, pause = appel("MISC::_GET_PAUSE_STATE_FLAGS", "->b")
    return pause == true
end

-- État
local niveau: string = "ferme" -- "ferme", "categories", "poses" ou "attente"
local derniere_categorie = 1 -- numéro dans CATEGORIES
local categories_affichees: { number } = {} -- lignes du menu -> numéros dans CATEGORIES
local gauche_tenu = 0.0 -- s depuis que la croix gauche est enfoncée (-1 : déjà déclenchée)
local APPUI_LONG = 0.5 -- s : un appui bref reste aux menus du jeu (boutiques…)
local pad_note = false
local CROIX_GAUCHE = vise.joaat("INPUT_GAME_MENU_LEFT")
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
    for i, c in CATEGORIES do
        if ensemble or not c.duo then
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
        pcall(Textes.rendre)
    end)
end

-- Pour Infractions : la pose en cours (les passants réagissent tant que « Pee » dure).
vise.exports.provide("animations.pose", function(): string?
    return if pose ~= nil then pose.nom else nil
end)

log("prêt : appui long sur la croix gauche ouvre le menu des animations")

vise.on_tick(function(dt: number)
    local event, row = ListMenu.update()
    local ped = joueur()
    if ped == nil then
        return
    end

    -- Croix gauche (à pied ; en véhicule elle reste à la radio) : ouvre ou ferme le menu.
    -- La croix gauche se lit de deux façons : par le jeu (action de menu « gauche », la même
    -- famille que celle que lit la liste) et par VISE, au cas où l'une manquerait.
    local ok_jeu, jeu = appel("PAD::IS_CONTROL_PRESSED", "i32,u32->b", 0, CROIX_GAUCHE)
    local gauche = (ok_jeu and jeu == true) or vise.input.pad_is_down("DPAD_LEFT")
    -- Appui long seulement : les menus du jeu (boutiques) se naviguent par appuis brefs.
    local pad = false
    if not gauche then
        gauche_tenu = 0
    elseif gauche_tenu >= 0 then
        gauche_tenu += dt
        if gauche_tenu >= APPUI_LONG then
            pad = true
            gauche_tenu = -1
        end
    end
    if not pad_note then
        pad_note = true
        log(string.format("manette : %s (%s, %s)", tostring(vise.input.pad_name()), vise.input.pad_type(),
            vise.input.pad_backend()))
    end
    -- Un menu du jeu est ouvert (boutique de vêtements, concession, pause…) : la croix gauche
    -- appartient à ce menu, comme pour les actions du jeu. On ne l'utilise pas.
    if pad and niveau == "ferme" and menu_du_jeu() then
        pad = false
    end
    if pad then
        if niveau ~= "ferme" then
            a_ouvrir = nil
            fermer()
        elseif a_pied(ped) then
            ouvrir_categories()
        end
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
            if CATEGORIES[sous_menu].duo then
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
    if niveau == "ferme" and pose_chrono > 0.6 and bouge() then
        -- Sortie normale du scénario (le personnage se relève), puis la tâche est relâchée sans
        -- être coupée net.
        appel("PED::SET_PED_SHOULD_PLAY_NORMAL_SCENARIO_EXIT", "h->", ped)
        appel("TASK::CLEAR_PED_TASKS", "h,b->", ped, false)
        log(string.format("sortie de « %s » après %.0f s", p.nom, pose_chrono))
        pose = nil
    end
end)
