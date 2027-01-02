--!strict
-- Sport : tenir un exercice du menu une minute compte comme une séance dans l'appli Fitness du jeu (le module du mod l'écrit).
-- Une séance de chaque sorte (force, cardio) par jour du jeu et par personnage ; pendant les menus, la minute ne passe pas.
local Sport = {}

local SORTE = { strength = 0, cardio = 1 }
local faits: { [string]: number } = {}
do
    local lus = vise.storage.get("sport")
    if type(lus) == "table" then
        for k, v in lus :: { [any]: any } do
            if type(k) == "string" and type(v) == "number" then
                faits[k] = v
            end
        end
    end
end
local temps, compte = 0.0, false
local attendue = ""

local function jour(): number?
    local function lire(nom: string): number?
        local ok, n = pcall(vise.native.call, nom, "->i32")
        return if ok and type(n) == "number" then n else nil
    end
    local a, m, j = lire("CLOCK::GET_CLOCK_YEAR"), lire("CLOCK::GET_CLOCK_MONTH"), lire("CLOCK::GET_CLOCK_DAY_OF_MONTH")
    return if a ~= nil and m ~= nil and j ~= nil then a * 10000 + m * 100 + j else nil
end
local function dire(titre: string)
    pcall((vise :: any).gameui.notice, "tip", titre, "", nil, 5)
end

function Sport.commencer()
    temps, compte = 0, false
end

function Sport.suivre(dt: number, sorte: string, duree: number, femme: boolean)
    if compte then
        return
    end
    temps += dt
    if temps < duree then
        return
    end
    compte = true
    local cle = (if femme then "lucia_" else "jason_") .. sorte
    local j = jour()
    if j ~= nil and faits[cle] == j then
        vise.log("animations: " .. cle .. " : déjà compté aujourd'hui")
        dire(if sorte == "cardio" then "Cardio already done today" else "Strength already done today")
        return
    end
    if j ~= nil then
        faits[cle] = j
        vise.storage.set("sport", faits)
    end
    local prec = vise.storage.get("request")
    local id = (if type(prec) == "table" and type(prec.id) == "number" then prec.id else 0) + 1
    attendue = cle
    vise.storage.set("request", { id = id, skill = SORTE[sorte], who = if femme then 1 else 0 })
    vise.log(string.format("animations: %s : %.0f s tenues, séance demandée", cle, temps))
end

vise.events.on("animations.sport", function(m: any)
    if type(m) ~= "table" or attendue == "" then
        return
    end
    local cardio = string.find(attendue, "cardio", 1, true) ~= nil
    if m.state == "counted" then
        dire(if cardio then "Cardio workout done" else "Strength workout done")
    elseif m.state == "full" then
        dire("Go to a gym to reach the next level")
    else
        faits[attendue] = nil -- pas comptée : la journée n'est pas perdue
        vise.storage.set("sport", faits)
    end
    attendue = ""
end)

return Sport
