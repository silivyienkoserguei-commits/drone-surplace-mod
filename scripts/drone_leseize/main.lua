-- ============================================================================
-- Drone surplace — mod Lua pour ViceHook (GTA VI, mode histoire)
-- v1.11.3
--
-- Chaque drone verrouille une cible différente (aucun recouvrement de tirs
-- sur un même PNJ), quel que soit le mode.
--
-- v1.11.3 : correctifs langue — `lang` et `t` déclarés en tête de fichier
--           (sinon les fonctions définies avant le bloc i18n plantaient :
--           déploiement qui coupait le script, barre d'information et F3
--           inactifs après déploiement) ; libellés du menu recalculés à
--           l'affichage, le changement de langue s'applique immédiatement.
-- v1.11.2 : la langue sélectionnée dans le menu s'applique à tout le mod
--           (menu, notifications, barre d'information, page ViceMenu).
-- v1.11.0 : sélection de la langue du mod (français, anglais, turc, allemand,
--           espagnol, arabe, russe) dans le menu ; choix mémorisé dans
--           config.ini ([menu] lang).
-- v1.10.0 : touche d'ouverture du menu configurable depuis le menu ;
-- choix mémorisé dans config.ini ([menu] open), par défaut F3.
--
-- Touche F3 : ouvre/ferme le menu « Leseize — Mod drone »,
-- navigué avec le D-pad de la manette (Haut/Bas) ou les flèches du clavier ;
-- validation avec A (manette) ou Entrée/Espace (clavier) ; fermeture avec B
-- ou Retour. Entrées du menu : déployer, rappel d'un drone, rappel de tous,
-- balayage, clear all, protection, attaque au repère, statut.
--
-- Raccourcis clavier : F13 déployer/rappeler tous, F14 balayage, F15 clear all.
--
-- Mode balayage : les drones patrouillent en cercle (~100 m de circonférence,
--   rayon réglable PATROL_RADIUS) autour du joueur, esquivent les obstacles par
--   sondes raycast et suivent le sol. Toute personne hostile ou armée dans 60 m
--   du drone est marquée sur la mini-map (rouge = hostile, jaune = armé).
--
-- Mode clear all : les drones traquent activement les cibles comme le ferait
--   un drone piloté : chacun se charge d'une zone (1 drone = toute la zone,
--   2 = nord/sud, 3 = tiers, 4 = nord/sud/est/ouest, autour du joueur). Le
--   drone vole vers sa cible, se place au-dessus d'elle ou ajuste son altitude
--   pour regagner la ligne de vue, tire à 360° et achève la cible à courte
--   portée. Une fois la cible supprimée, il reprend sa patrouille ou revient à
--   son point d'origine. Les PNJ à vue dans les 60 m sont aussi supprimés
--   (civils compris). À utiliser avec discernement.
--
-- Mode protection (deux variantes) : les drones reviennent au-dessus du
--   joueur et se placent en formation autour de lui (répartis uniformément).
--   Ils le suivent partout où il va — esquive d'obstacles et veille
--   d'altitude conservées. En véhicule, les drones montent à 25 m
--   d'altitude et adaptent leur vitesse à la sienne.
--     « hostiles et armés » : n'engagent que les personnes hostiles ou
--       portant une arme (les civils sont épargnés) ;
--     « tout le monde » : engagent tout PNJ vivant à portée, hostile ou non.
--   Second appel du même niveau : les drones stationnent à leur position
--   actuelle ; appeler l'autre niveau commute à la volée.
--
-- Mode attaque au repère : si le joueur a posé un marker sur la carte, les
--   drones attaquent tout PNJ vivant à proximité — hostiles ou non — dans un
--   rayon de 80 m autour du repère, avec la même intelligence (esquive
--   d'obstacles, veille d'altitude, poursuite). Second appel : retour aux
--   positions d'origine. Protection et repère sont mutuellement exclusifs
--   (s'activer l'un désactive l'autre).
--
-- Les drones sont visibles sur la mini-map (marqueur bleu qui les suit).
--
-- Le drone stationne sur place et tire sur toute personne hostile dans un
-- rayon de 60 m. Une arme visible est fixée sous le drone si un modèle existe.
--
-- Installation : dossier persistent des mods Lua,
-- %LOCALAPPDATA%\vodka\mods\scripts\drone_leseize\ (main.lua + manifest.ini),
-- puis relance du jeu. Désinstallation : supprimer ce dossier, rien d'autre
-- n'est écrit dans le jeu.
-- ============================================================================

-- --- Réglages ----------------------------------------------------------------
-- --- Anticipation i18n ------------------------------------------------------------
-- `lang` et la fonction de traduction `t` sont déclarées ici, au plus tôt, pour
-- que TOUTES les fonctions du mod puissent les utiliser — y compris celles
-- définies avant le bloc « Langues / i18n ». Sans cette anticipation, une
-- fonction définie plus tôt résoudrait `t` comme une globale inexistante (nil)
-- et planterait à l'exécution.
local lang   -- langue active (« fr » par défaut) ; assignée par le bloc i18n
local t      -- fonction de traduction ; assignée par le bloc i18n

local MAX_DRONES  = 4              -- nombre maximal de drones simultanés
local ALTITUDE    = 6.0            -- hauteur du stationnement au-dessus du sol (m)
local SECOND_OFFSET = 2.5          -- décalage horizontal du 2e drone (m), pour
                                   -- éviter qu'il n'apparaisse dans le premier
local RANGE       = 60.0           -- rayon de protection / de vue (m)
local FIRE_MS     = 130            -- intervalle entre deux tirs (ms)
local SCAN_MS     = 400            -- intervalle d'analyse des cibles (ms)
local FIRE_DAMAGE = 12             -- dégâts par balle
local DRONE_MODEL = "dzy200"       -- nom du modèle (liste de spawn ViceMenu)
local WEAPON_HASH = 0xA13BCF8E     -- « Assault Rifle » : sons/impacts des tirs
local OWNER_TAG   = "drone-surplace"
local INVINCIBLE  = true           -- true : le drone ne peut pas être détruit
local GUN_DROP    = 0.30           -- l'arme visible est fixée 0,30 m sous le drone
local MUZZLE_DROP = 0.5            -- départ des balles : 50 cm sous le drone,
                                   -- hors de son propre modèle (fin des impacts
                                   -- « le drone se tire sur lui-même »)
-- Mode balayage ---------------------------------------------------------------
local PATROL_RADIUS = 16.0         -- rayon du cercle de patrouille (m) :
                                   -- circonférence ~100 m (2 x pi x 16).
                                   -- Augmente ce nombre pour un cercle plus
                                   -- large, mais attention : la collision du
                                   -- monde n'est fiable que près du joueur ;
                                   -- au-delà de ~60 m, l'esquive peut manquer
                                   -- des immeubles (limite documentée ViceHook).
local PATROL_SPEED  = 6.0          -- vitesse de patrouille (m/s)
local MARK_RADIUS   = 60.0         -- rayon de marquage mini-map autour du drone
local MARK_SCAN_MAX = 40           -- max de PNJ analysés pour le marquage
local MAX_MARKS     = 12           -- max de PNJ marqués par drone
-- Mode clear all ---------------------------------------------------------------
local CLEAR_MS   = 700             -- intervalle entre deux vagues (ms)
local CLEAR_MAX  = 6               -- max de PNJ supprimés par vague et par drone
-- Chasse active (clear all) : le drone va chercher sa cible.
local HUNT_RADIUS  = 100.0         -- rayon de détection des cibles à traquer (m)
local HUNT_SPEED   = 10.0          -- vitesse de poursuite (m/s)
local ENGAGE_DIST  = 6.0           -- distance maintenue devant la cible (m)
local ENGAGE_ALT   = 3.0           -- altitude maintenue au-dessus de la cible (m)
local EXECUTE_DIST = 5.0           -- à moins de cette distance avec ligne de vue,
                                   -- la cible est achevée directement (m)
-- Mode protection -------------------------------------------------------------
local FORMATION_RADIUS = 2.5       -- rayon de la formation autour du joueur (m)
local PROTECT_CAR_ALT  = 25.0      -- altitude de formation en véhicule (m)
-- Mode attaque au repère -------------------------------------------------------
local ZONE_RADIUS = 80.0           -- rayon d'attaque autour du marker (m)
-- Modèles d'arme essayés dans l'ordre pour l'arme visible : le premier que le
-- jeu connaît est fixé sous le drone. Si aucun n'existe, le drone tire sans
-- arme visible (tirs scriptés, depuis sous le drone). À affiner avec le nom
-- exact d'un modèle d'arme trouvé dans la liste de spawn de ViceMenu.
local GUN_MODELS  = { "prop_weap_assault_rifle", "prop_assault_rifle_01",
                      "prop_weap_rifle_01", "prop_w_assault_rifle" }
-- Secours si aucun modèle d'arme n'est connu du jeu : un PNJ auxiliaire
-- reçoit la collection d'armes « SMG tactique » (haches vérifiées dans les
-- mods existants : télékinesie.luau et lib npc_director.luau), lâche son
-- arme, que ce module téléporte sous le drone puis y fixe. Le PNJ est
-- supprimé aussitôt ; l'arme est rendue non ramassable.
local HELPER_PED_MODEL = "a_m_y_aa_tourist_casual_mixed_mid_00" -- doc officielle de spawn
local LO_SMG         = 0x6484B32E -- collection « lo_mission_default_smg_tactical »
local REASON_LOADOUT = 0x066532DD -- raison « LoadOut » (npc_director.luau)

-- --- État du mod ---------------------------------------------------------------
-- Chaque drone actif est une entrée de `drones` :
--   { ent, gun, anchor, homeAnchor, zoneHold, target, huntTarget, mapMark,
--     marked, center, patrolAngle, hoverTimer, fireTimer, scanTimer }
local drones = {}

-- Menu « Leseize » (touche configurable — défaut F3 ; navigation D-pad/flèches).
local menuOpen = false             -- menu affiché ?
local menuSel  = 1                 -- entrée sélectionnée
local wasA           -- état de A la frame précédente (détection de pression)
local wasB           -- état de B la frame précédente
local wasUp          -- état de Haut la frame précédente (manette)
local wasDown        -- état de Bas la frame précédente (manette)
local capturing      -- attribution d'une nouvelle touche en cours ?
local capturedName   -- nom de la touche captée (on_key), en attente d'application
local captureWaitRelease -- ignorer les événements jusqu'au relâchement de la
                         -- touche de validation (ordre on_key/on_frame variable)
local menuKey = "F3" -- touche d'ouverture configurée (config.ini : [menu] open)
local currentKey     -- touche pour laquelle un hotkey est enregistré

local patrolOn   = false           -- mode balayage actif ?
local clearAllOn = false           -- mode clear all actif ?
local clearTimer = nil             -- timer du clear all
local clearErrs  = 0               -- erreurs consécutives du clear all
local protectOn  = false           -- mode protection actif ?
local protectLevel = nil           -- "def" : hostiles et armés ; "all" : tout PNJ
local zoneActive = false           -- mode attaque au repère actif ?
local zonePos    = nil             -- position du marker visé (captée à l'activation)

--- Distance 3D entre deux positions.
local function dist3(a, b)
  local dx, dy, dz = a.x - b.x, a.y - b.y, a.z - b.z
  return math.sqrt(dx * dx + dy * dy + dz * dz)
end

--- L'entité existe-t-elle toujours dans le monde ?
local function exists(e)
  return e ~= nil and vh.native("ENTITY::DOES_ENTITY_EXIST", e) == true
end

--- Le ped est-il vivant ? Un ped tué peut garder une santé > 0 pendant son
--- animation de mort : IS_PED_DEAD_OR_DYING (corroborée dans natives.h) est
--- le contrôle fiable — sans lui, les drones restaient focalisés sur des
--- cadavres que la simple santé > 0 croyait encore vivants.
local function alive(ped)
  if not exists(ped) then return false end
  if (vh.native("ENTITY::GET_ENTITY_HEALTH", ped) or 0) <= 0 then return false end
  local ok, dead = pcall(vh.native, "PED::IS_PED_DEAD_OR_DYING", ped, true)
  if ok and dead == true then return false end
  return true
end

-- --- Marqueurs mini-map (wrapper sûrs) -----------------------------------------
-- marker_add_for suit l'entité automatiquement. Si l'API manque (ancienne
-- version de ViceHook), le mod continue sans marqueurs.
local function addMark(ent, colour)
  if not vh.marker_add_for then return nil end
  local ok, id = pcall(vh.marker_add_for, ent, "objective")
  if not ok or id == nil or id == false then return nil end
  if colour and vh.marker_colour then pcall(vh.marker_colour, id, colour) end
  return id
end

local function delMark(id)
  if id == nil then return end
  if vh.marker_remove then pcall(vh.marker_remove, id) end
end

-- --- Hostilité ------------------------------------------------------------------
-- Une personne est hostile si :
--   * elle est en train de tirer à moins de RANGE m du joueur, ou
--   * elle est en combat contre le joueur (même sans tirer à cet instant), ou
--   * sa relation avec le joueur est « haine » (valeur >= 5).
-- Heuristique volontairement large côté tir ; à affiner si besoin.
local function isHostile(ped, me, mePos)
  if vh.native("PED::IS_PED_SHOOTING", ped) then
    local pPos = vh.native("ENTITY::GET_ENTITY_COORDS", ped, true)
    if pPos ~= nil and dist3(pPos, mePos) <= RANGE then return true end
  end
  if vh.native("PED::IS_PED_IN_COMBAT", ped, me) then return true end
  local rel = vh.native("PED::GET_RELATIONSHIP_BETWEEN_PEDS", ped, me)
  return rel ~= nil and rel >= 5
end

--- Le ped tient-il une arme ? (IS_PED_ARMED, type 0 = toute arme ; signature
--- présente dans la base de natives locale mais sans confirmation C++ : le
--- résultat n'est utilisé que pour un marquage cosmétique, jamais pour tuer.)
local function isArmed(ped)
  local ok, r = pcall(vh.native, "WEAPON::IS_PED_ARMED", ped, 0)
  return ok and r == true
end

-- --- Zones de chasse (mode clear all) ---------------------------------------------
-- Avec n drones, le tour complet autour du joueur est réparti en n secteurs de
-- largeur 360/n°. Avec 4 drones, cela correspond aux quadrants nord/sud/est/
-- ouest. La fonction renvoie la direction-unité du centre du secteur du drone,
-- ou nil s'il n'y qu'un seul drone (alors il couvre toute la zone).
-- Pas de math.atan : la membership d'un secteur se teste avec un produit
-- scalaire (portable entre toutes les versions de Lua).
local function sectorDir(d)
  local n = #drones
  if n <= 1 then return nil end
  for i, v in ipairs(drones) do
    if v == d then
      local a = (i - 1) * (2 * math.pi / n)
      return { x = math.cos(a), y = math.sin(a) }
    end
  end
  return nil
end

--- Cherche la cible à traquer pour le drone : PNJ vivant dans HUNT_RADIUS et
--- dans son secteur (autour du joueur). La cible courante est conservée si
--- elle reste valide (évite un changement de cible à chaque balayage).
--- `taken` : cibles déjà verrouillées par les autres drones (une cible par
--- drone, quel que soit le mode).
local function findHuntTarget(d, dPos, me, mePos, taken)
  if alive(d.huntTarget) and not (taken and taken[d.huntTarget]) then
    local tPos = vh.native("ENTITY::GET_ENTITY_COORDS", d.huntTarget, true)
    if tPos and dist3(tPos, dPos) <= HUNT_RADIUS then
      return d.huntTarget
    end
  end
  local peds = vh.nearby("ped", dPos, HUNT_RADIUS)
  if not peds then return nil end
  local sdir = sectorDir(d)
  local halfCos = sdir and math.cos(math.pi / #drones) or nil
  local best, bestD = nil, math.huge
  for _, ped in ipairs(peds) do
    if ped ~= me and not (taken and taken[ped]) and alive(ped) then
      local pPos = vh.native("ENTITY::GET_ENTITY_COORDS", ped, true)
      if pPos then
        local dd = dist3(pPos, dPos)
        if dd <= HUNT_RADIUS and dd < bestD then
          local inZone = true
          if sdir then
            local rx, ry = pPos.x - mePos.x, pPos.y - mePos.y
            local rl = math.sqrt(rx * rx + ry * ry)
            if rl > 0.5 then
              inZone = (rx / rl * sdir.x + ry / rl * sdir.y) >= halfCos
            end
          end
          if inZone then best, bestD = ped, dd end
        end
      end
    end
  end
  return best
end

-- --- Tir ------------------------------------------------------------------------
-- Les tirs sont scriptés avec la native de balle unique (tracer, son et impacts
-- inclus, avec dégâts à l'impact). Si l'arme visible est fixée sous le drone,
-- les tirs partent de sa position ; sinon, de MUZZLE_DROP sous le drone.
local function shootAt(d, ped)
  local from = vh.native("ENTITY::GET_ENTITY_COORDS", d.ent, true)
  local to   = vh.native("ENTITY::GET_ENTITY_COORDS", ped, true)
  if not from or not to then return false end
  -- Sans arme visible, les balles partent 50 cm sous le drone : assez bas
  -- pour être hors de son propre modèle, sinon chaque balle le percutante
  -- dès sa naissance. Avec une arme fixée, départ 25 cm sous l'arme : la
  -- balle ne touche ni le modèle d'arme ni le corps du drone — un impact
  -- immédiat annule le traceur et le son (balles « invisibles »).
  local muzzle = { x = from.x, y = from.y, z = from.z - MUZZLE_DROP }
  if d.gun ~= nil and exists(d.gun) then
    local g = vh.native("ENTITY::GET_ENTITY_COORDS", d.gun, true)
    if g then muzzle = { x = g.x, y = g.y, z = g.z - 0.25 } end
  end
  -- Tir dégénéré évité : une trajectoire trop courte produit un traceur
  -- invisible et sans son.
  local mdx, mdy, mdz = to.x - muzzle.x, to.y - muzzle.y, to.z - muzzle.z
  if mdx * mdx + mdy * mdy + mdz * mdz < 1.0 then return false end
  local me = vh.native("PLAYER::PLAYER_PED_ID")
  pcall(vh.native, "MISC::SHOOT_SINGLE_BULLET_BETWEEN_COORDS",
    { x = muzzle.x, y = muzzle.y, z = muzzle.z }, -- départ : le canon
    { x = to.x,   y = to.y,   z = to.z + 0.3 },   -- viser bas (les tests en
                                   -- jeu montraient des balles au-dessus des
                                   -- têtes avec +0,9 ; à ajuster si besoin)
    FIRE_DAMAGE,      -- dégâts
    false,            -- le tireur n'est pas le joueur (c'est le script)
    WEAPON_HASH,      -- arme : sons, impacts et traces
    me,               -- propriétaire des tirs : le joueur
    true,             -- audible : son de tir
    RANGE + 40.0,     -- portée de la balle : doit couvrir les 60 m
    false)            -- balle visible (tracer)
  return true
end

-- --- Déclaration anticipée : plusieurs ticks (hoverTick, clearAllTick)
-- appellent removeDrone, défini plus bas.
local removeDrone

-- --- Marquage mini-map (hostiles et armés) --------------------------------------
-- Intégré au scan périodique : retire les marques périmées, ajoute celles des
-- nouveaux hostiles/armés dans MARK_RADIUS du drone, dans la limite de
-- MAX_MARKS pour ne pas saturer la mini-map.
local function refreshMarks(d, peds, dPos, me, mePos)
  d.marked = d.marked or {}
  -- 1) Retire les marques devenues inutiles (ped mort, sorti du rayon…).
  for i = #d.marked, 1, -1 do
    local m = d.marked[i]
    local keep = false
    if exists(m.ped) and alive(m.ped) then
      local pPos = vh.native("ENTITY::GET_ENTITY_COORDS", m.ped, true)
      if pPos and dist3(pPos, dPos) <= MARK_RADIUS then keep = true end
    end
    if not keep then
      delMark(m.id)
      table.remove(d.marked, i)
    end
  end
  -- 2) Ajoute les nouveaux marquages, dans la limite de MAX_MARKS.
  if #d.marked >= MAX_MARKS or not peds then return end
  local seen = 0
  for _, ped in ipairs(peds) do
    if #d.marked >= MAX_MARKS or seen >= MARK_SCAN_MAX then break end
    seen = seen + 1
    if ped ~= me and alive(ped) then
      local pPos = vh.native("ENTITY::GET_ENTITY_COORDS", ped, true)
      if pPos and dist3(pPos, dPos) <= MARK_RADIUS then
        local col
        if isHostile(ped, me, mePos) then
          col = "red"
        elseif isArmed(ped) then
          col = "yellow"
        end
        if col then
          local known = false
          for _, m in ipairs(d.marked) do
            if m.ped == ped then known = true break end
          end
          if not known then
            local id = addMark(ped, col)
            if id then d.marked[#d.marked + 1] = { ped = ped, id = id } end
          end
        end
      end
    end
  end
end

-- --- Boucles périodiques (une triplette de timers par drone) ---------------------

--- Recherche la cible hostile la plus proche dans RANGE m du drone, puis
--- rafraîchit le marquage mini-map.
local function scanTick(d)
  d.target = nil
  local me    = vh.native("PLAYER::PLAYER_PED_ID")
  local dPos  = exists(d.ent) and vh.native("ENTITY::GET_ENTITY_COORDS", d.ent, true) or nil
  if not exists(me) or not dPos then return end
  local mePos = vh.native("ENTITY::GET_ENTITY_COORDS", me, true)
  if not mePos then return end

  -- Cibles déjà verrouillées par les autres drones : chaque drone a sa propre
  -- cible, quel que soit le mode. Les scans s'exécutant séquentiellement
  -- (thread Lua unique), le verrou d'un drone est toujours visible par les
  -- autres au scan suivant — aucun recouvrement de tirs sur un même PNJ.
  local taken = {}
  for _, o in ipairs(drones) do
    if o ~= d then
      if o.target then taken[o.target] = true end
      if o.huntTarget then taken[o.huntTarget] = true end
    end
  end

  -- Mode repère : la zone d'analyse devient le marker (ZONE_RADIUS m) au
  -- lieu du drone (RANGE m).
  local analysePos, analyseR = dPos, RANGE
  if zoneActive and zonePos then
    analysePos, analyseR = zonePos, ZONE_RADIUS
  end
  local peds = vh.nearby("ped", analysePos, analyseR)
  if not peds then return end

  -- Candidats, du plus proche au plus loin. Au repère, tout PNJ vivant est
  -- une cible ; en mode protection, les personnes armées le sont aussi (en
  -- plus des hostiles). La ligne de vue n'est vérifiée que dans l'ordre,
  -- jusqu'à la première cible valide.
  local cands = {}
  for _, ped in ipairs(peds) do
    if ped ~= me and not taken[ped] and alive(ped) then
      local hostile
      if zoneActive or (protectOn and protectLevel == "all") then
        -- Au repère ou en protection totale : tout PNJ vivant, hostile ou non.
        hostile = true
      else
        hostile = isHostile(ped, me, mePos)
        if not hostile and protectOn then
          hostile = isArmed(ped)
        end
      end
      if hostile then
        local pPos = vh.native("ENTITY::GET_ENTITY_COORDS", ped, true)
        if pPos then
          cands[#cands + 1] = { ped = ped, d = dist3(pPos, dPos) }
        end
      end
    end
  end
  table.sort(cands, function(a, b) return a.d < b.d end)
  for _, c in ipairs(cands) do
    if vh.native("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY", d.ent, c.ped, false, false) then
      d.target = c.ped
      break
    end
  end

  refreshMarks(d, peds, dPos, me, mePos)

  -- Chasse (clear all) : cible verrouillée dans la zone du drone.
  if clearAllOn then
    d.huntTarget = findHuntTarget(d, dPos, me, mePos, taken)
  elseif d.huntTarget then
    d.huntTarget = nil
  end
end

--- Tire sur la cible courante si elle est toujours valide.
local function fireTick(d)
  if not exists(d.ent) or not alive(d.target) then d.target = nil return end
  local dPos = vh.native("ENTITY::GET_ENTITY_COORDS", d.ent, true)
  local tPos = vh.native("ENTITY::GET_ENTITY_COORDS", d.target, true)
  if not dPos or not tPos then d.target = nil return end
  -- Rayon d'engagement : autour du drone en temps normal, autour du marker en
  -- mode repère.
  local cPos, maxR = dPos, RANGE + 5.0
  if zoneActive and zonePos then cPos, maxR = zonePos, ZONE_RADIUS + 5.0 end
  if dist3(cPos, tPos) > maxR then return end
  if not vh.native("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY", d.ent, d.target, false, false) then
    return
  end
  -- Orienter le drone vers la cible, puis tirer.
  local heading = vh.native("MISC::GET_HEADING_FROM_VECTOR_2D", tPos.x - dPos.x, tPos.y - dPos.y)
  if heading then vh.native("ENTITY::SET_ENTITY_HEADING", d.ent, heading) end
  shootAt(d, d.target)
end

--- Rotation d'un vecteur 2D (esquive : directions de repli autour de la visée).
--- Pas de math.atan2 : absent de Lua 5.3+, et math.atan n'y a pas la même
--- signature partout — la rotation vectorielle suffit et est portable.
local function rot2(x, y, a)
  local c, s = math.cos(a), math.sin(a)
  return x * c - y * s, x * s + y * c
end

--- Patrouille circulaire (mode balayage) : le drone avance d'un pas sur le
--- cercle autour de son centre, suit le sol sous le point visé (sonde
--- descendante) et esquive les obstacles (sondes horizontales : si la route
--- est barrée, il cherche une direction libre en tournant autour de la visée ;
--- si tout est bloqué, demi-tour sur le cercle).
local function patrolTick(d)
  if not exists(d.ent) then
    removeDrone(d)
    vh.notify(t("drone_lost"))
    return
  end
  local pos = vh.native("ENTITY::GET_ENTITY_COORDS", d.ent, true)
  if not pos or not d.center then return end

  -- Avance angulaire sur le cercle (1 pas par tick de 100 ms).
  local step = (PATROL_SPEED / PATROL_RADIUS) * 0.1
  d.patrolAngle = (d.patrolAngle or 0) + step * (d.patrolDir or 1)

  -- Point visé sur le cercle.
  local wx = d.center.x + math.cos(d.patrolAngle) * PATROL_RADIUS
  local wy = d.center.y + math.sin(d.patrolAngle) * PATROL_RADIUS

  -- Altitude : sol sous le point visé (sonde descendante, qui commence sous
  -- l'arme fixée pour ne pas la percuter), sinon l'ancre de déploiement.
  local targetZ = d.anchor and d.anchor.z or pos.z
  if vh.raycast then
    local g = vh.raycast({ x = wx, y = wy, z = pos.z - 1.0 },
                         { x = wx, y = wy, z = pos.z - 60.0 },
                         { ignore = d.ent })
    if g and g.pos then targetZ = g.pos.z + ALTITUDE end
  end

  -- Esquive d'obstacle : la route vers le point visé est-elle libre ?
  local dirX, dirY = wx - pos.x, wy - pos.y
  local dl = math.sqrt(dirX * dirX + dirY * dirY)
  if dl > 0.001 then dirX, dirY = dirX / dl, dirY / dl end

  if vh.raycast then
    local blocked = vh.raycast(pos, { x = wx, y = wy, z = pos.z }, { ignore = d.ent })
    if blocked and blocked.pos then
      -- Route barrée : cherche une direction libre en tournant autour de la
      -- visée initiale (±25°, ±50°, ±75°, ±100°, ±150°, ±180°…).
      local found = false
      local offsets = { 0.45, -0.45, 0.9, -0.9, 1.4, -1.4, 1.9, -1.9, 2.6, -2.6 }
      for _, off in ipairs(offsets) do
        local rx, ry = rot2(dirX, dirY, off)
        local px = pos.x + rx * 12.0
        local py = pos.y + ry * 12.0
        local probe = vh.raycast({ x = pos.x, y = pos.y, z = pos.z },
                                 { x = px, y = py, z = pos.z },
                                 { ignore = d.ent })
        if not (probe and probe.pos) then
          wx, wy = px, py   -- direction libre : on la vise à la place
          found = true
          break
        end
      end
      if not found then
        -- Tout est bloqué : demi-tour sur le cercle.
        d.patrolDir = -(d.patrolDir or 1)
      end
    end
  end

  -- Déplacement fluide vers le point visé, à PATROL_SPEED, avec l'altitude
  -- qui converge doucement vers targetZ.
  local mx, my = wx - pos.x, wy - pos.y
  local ml = math.sqrt(mx * mx + my * my)
  if ml > 0.001 then
    local sp = math.min(PATROL_SPEED * 0.1, ml)
    local nx = pos.x + (mx / ml) * sp
    local ny = pos.y + (my / ml) * sp
    local nz = pos.z + (targetZ - pos.z) * 0.15
    vh.native("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", d.ent,
      { x = nx, y = ny, z = nz }, true, true, true, 0.0)
    local heading = vh.native("MISC::GET_HEADING_FROM_VECTOR_2D", mx, my)
    if heading then vh.native("ENTITY::SET_ENTITY_HEADING", d.ent, heading) end
  end
  vh.native("ENTITY::SET_ENTITY_VELOCITY", d.ent, { x = 0, y = 0, z = 0 })
  if vh.native("ENTITY::IS_ENTITY_UPRIGHT", d.ent, 25.0) == false then
    vh.native("ENTITY::SET_ENTITY_ROTATION", d.ent, { x = 0, y = 0, z = 0 }, 0, true)
  end
end

--- Vol fluide vers une destination (vitesse en m/s, pas de téléportation),
--- avec le drone orienté vers sa destination.
local function flyToward(d, pos, dest, speed)
  local dx, dy, dz = dest.x - pos.x, dest.y - pos.y, dest.z - pos.z
  local l = math.sqrt(dx * dx + dy * dy + dz * dz)
  if l < 0.001 then return end
  local sp = math.min(speed * 0.1, l)
  local np = { x = pos.x + dx / l * sp,
               y = pos.y + dy / l * sp,
               z = pos.z + dz / l * sp }
  vh.native("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", d.ent, np, true, true, true, 0.0)
  local heading = vh.native("MISC::GET_HEADING_FROM_VECTOR_2D", dx, dy)
  if heading then vh.native("ENTITY::SET_ENTITY_HEADING", d.ent, heading) end
  vh.native("ENTITY::SET_ENTITY_VELOCITY", d.ent, { x = 0, y = 0, z = 0 })
end

--- Si la route directe est barrée, cherche une direction libre à proximité
--- (esquive d'obstacle). Renvoie le point à viser. Le drone étant invincible,
-- si tout est bloqué il continue tout droit plutôt que de se figer.
local function steerAround(pos, dest, ent)
  if not vh.raycast then return dest end
  local blocked = vh.raycast(pos, dest, { ignore = ent })
  if not (blocked and blocked.pos) then return dest end
  local dx, dy = dest.x - pos.x, dest.y - pos.y
  local l = math.sqrt(dx * dx + dy * dy)
  if l < 0.001 then return dest end
  dx, dy = dx / l, dy / l
  local reach = math.min(l, 12.0)
  local offsets = { 0.8, -0.8, 1.6, -1.6, 2.4, -2.4 }
  for _, off in ipairs(offsets) do
    local c, s = math.cos(off), math.sin(off)
    local rx, ry = dx * c - dy * s, dx * s + dy * c
    local px, py = pos.x + rx * reach, pos.y + ry * reach
    local probe = vh.raycast(pos, { x = px, y = py, z = pos.z }, { ignore = ent })
    if not (probe and probe.pos) then
      return { x = px, y = py, z = dest.z }
    end
  end
  return dest
end

--- Poursuite d'une cible verrouillée (mode clear all) : le drone vole vers
--- elle, se place au-dessus (ENGAGE_ALT) à ENGAGE_DIST de distance, tire à
--- 360° dès que la ligne de vue est dégagée et l'achève à courte portée. Si
-- la cible se cache, le drone grimpe pour la survoler ; il ajuste son
--- altitude et sa position jusqu'à pouvoir la toucher.
local function huntTick(d)
  local t = d.huntTarget
  local tPos = vh.native("ENTITY::GET_ENTITY_COORDS", t, true)
  if not tPos then d.huntTarget = nil return end
  local pos = vh.native("ENTITY::GET_ENTITY_COORDS", d.ent, true)
  if not pos then return end
  local dist = dist3(pos, tPos)

  local los = vh.native("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY",
    d.ent, t, false, false)
  local hdx, hdy = tPos.x - pos.x, tPos.y - pos.y
  local hl = math.sqrt(hdx * hdx + hdy * hdy)
  if hl > 0.001 then hdx, hdy = hdx / hl, hdy / hl end

  -- Position voulue : devant la cible, à ENGAGE_ALT au-dessus d'elle. Si la
  -- ligne de vue est bloquée alors que le drone est tout proche, il grimpe
  -- pour survoler l'obstacle (la cible se cache derrière un immeuble, un mur…).
  local desiredZ = tPos.z + ENGAGE_ALT
  if not los and hl < ENGAGE_DIST + 4.0 then
    desiredZ = tPos.z + ENGAGE_ALT + 4.0
  end
  local dest = { x = tPos.x - hdx * ENGAGE_DIST,
                 y = tPos.y - hdy * ENGAGE_DIST,
                 z = desiredZ }

  if dist > ENGAGE_DIST + 1.0 or not los then
    -- Pas encore en position de tir : vole vers la cible (esquive incluse).
    flyToward(d, pos, steerAround(pos, dest, d.ent), HUNT_SPEED)
  else
    -- En position avec ligne de vue : orientation vers la cible (tir à 360°),
    -- tir scripté, puis achèvement direct à courte portée.
    local heading = vh.native("MISC::GET_HEADING_FROM_VECTOR_2D", hdx, hdy)
    if heading then vh.native("ENTITY::SET_ENTITY_HEADING", d.ent, heading) end
    vh.native("ENTITY::SET_ENTITY_VELOCITY", d.ent, { x = 0, y = 0, z = 0 })
    shootAt(d, t)
    if dist <= EXECUTE_DIST then
      pcall(vh.native, "ENTITY::SET_ENTITY_HEALTH", t, 0, nil, false, false)
    end
  end
end

--- Maintien du stationnement, avec les priorités suivantes :
---   1. clear all avec cible verrouillée : poursuite (huntTick) ;
---   2. mode repère actif : vol fluide vers le marker (esquive + altitude) ;
---   3. protection active : suivi du joueur en formation ;
---   4. balayage actif : patrouille circulaire (patrolTick) ;
---   5. clear all sans cible : retour fluide au point d'origine ;
---   6. sinon : stationnement sur place (ancre).
local function hoverTick(d)
  if not exists(d.ent) then
    removeDrone(d)
    vh.notify(t("drone_lost"))
    return
  end
  if clearAllOn and alive(d.huntTarget) then
    huntTick(d)
    return
  end
  d.huntTarget = nil
  if patrolOn and d.center then
    patrolTick(d)
    return
  end
  local pos = vh.native("ENTITY::GET_ENTITY_COORDS", d.ent, true)
  if not pos then return end

  -- Mode repère : rejoindre le point de retenue au-dessus du marker. Vol
  -- fluide avec esquive d'obstacles ; la veille d'altitude remonte le drone
  -- s'il survole un relief plus haut que le point de retenue.
  if zoneActive and d.zoneHold then
    local dx, dy = pos.x - d.zoneHold.x, pos.y - d.zoneHold.y
    local dh = math.sqrt(dx * dx + dy * dy)
    if dh > 3.0 or math.abs(pos.z - d.zoneHold.z) > 4.0 then
      local dest = d.zoneHold
      if vh.raycast then
        local g = vh.raycast({ x = pos.x, y = pos.y, z = pos.z + 1.0 },
                             { x = pos.x, y = pos.y, z = pos.z - 80.0 },
                             { ignore = d.ent })
        if g and g.pos and dest.z < g.pos.z + ALTITUDE then
          dest = { x = dest.x, y = dest.y, z = g.pos.z + ALTITUDE }
        end
      end
      flyToward(d, pos, steerAround(pos, dest, d.ent), HUNT_SPEED)
      return
    end
  end

  -- Mode protection : suivre le joueur en formation au-dessus de lui. Le
  -- point de formation est recalculé à chaque tick (le joueur bouge) ; le
  -- vol est fluide avec esquive d'obstacles et la veille d'altitude remonte
  -- le drone s'il survole un relief. Une fois en formation, le drone reste
  -- au point calculé — aucun rappel vers l'ancre de déploiement.
  if protectOn then
    local me = vh.native("PLAYER::PLAYER_PED_ID")
    local mPos = me and vh.native("ENTITY::GET_ENTITY_COORDS", me, true)
    if mPos then
      -- En véhicule (native corroborée), le drone monte à PROTECT_CAR_ALT et
      -- adapte sa vitesse à celle du joueur (plancher HUNT_SPEED, plafond
      -- 40 m/s). Les appels sont protégés : en cas d'échec, comportement
      -- « à pied » par défaut.
      local inVeh, pSpeed = false, 0.0
      local okV, veh = pcall(vh.native, "PED::GET_VEHICLE_PED_IS_USING", me, false)
      if okV and veh ~= nil and exists(veh) then inVeh = true end
      local okS, sp = pcall(vh.native, "ENTITY::GET_ENTITY_SPEED", me)
      if okS and type(sp) == "number" then pSpeed = sp end
      local holdZ = mPos.z + (inVeh and PROTECT_CAR_ALT or ALTITUDE)
      -- Angle de formation : répartition uniforme autour du joueur.
      local n = #drones
      local ang = 0.0
      for i, v in ipairs(drones) do
        if v == d then ang = (i - 1) * (2 * math.pi / n) break end
      end
      local hold = { x = mPos.x + math.cos(ang) * FORMATION_RADIUS,
                     y = mPos.y + math.sin(ang) * FORMATION_RADIUS,
                     z = holdZ }
      local dx, dy = pos.x - hold.x, pos.y - hold.y
      local dh = math.sqrt(dx * dx + dy * dy)
      if dh > 2.0 or math.abs(pos.z - hold.z) > 3.0 then
        local dest = hold
        if vh.raycast then
          local g = vh.raycast({ x = pos.x, y = pos.y, z = pos.z + 1.0 },
                               { x = pos.x, y = pos.y, z = pos.z - 80.0 },
                               { ignore = d.ent })
          if g and g.pos and dest.z < g.pos.z + ALTITUDE then
            dest = { x = dest.x, y = dest.y, z = g.pos.z + ALTITUDE }
          end
        end
        local flySpeed = HUNT_SPEED
        if inVeh then
          flySpeed = math.min(math.max(HUNT_SPEED, pSpeed + 2.0), 40.0)
        end
        flyToward(d, pos, steerAround(pos, dest, d.ent), flySpeed)
        return
      end
      -- En formation : maintien de position, sans rappel vers l'ancre.
      vh.native("ENTITY::SET_ENTITY_VELOCITY", d.ent, { x = 0, y = 0, z = 0 })
      if vh.native("ENTITY::IS_ENTITY_UPRIGHT", d.ent, 25.0) == false then
        vh.native("ENTITY::SET_ENTITY_ROTATION", d.ent, { x = 0, y = 0, z = 0 }, 0, true)
      end
      return
    end
  end

  if clearAllOn then
    -- Retour fluide au point d'origine (le drone revient à son altitude
    -- d'origine au lieu d'être téléporté). En mode repère, l'ancre a été
    -- remplacée par le marker : le vrai point d'origine est homeAnchor.
    local home = d.homeAnchor or d.anchor
    if home and dist3(pos, home) > 1.5 then
      flyToward(d, pos, steerAround(pos, home, d.ent), HUNT_SPEED)
      return
    end
  end

  vh.native("ENTITY::SET_ENTITY_VELOCITY", d.ent, { x = 0, y = 0, z = 0 })
  if d.anchor then
    if math.abs(pos.x - d.anchor.x) > 0.25
      or math.abs(pos.y - d.anchor.y) > 0.25
      or math.abs(pos.z - d.anchor.z) > 0.25 then
      vh.native("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", d.ent, d.anchor, true, true, true, 0.0)
    end
  end
  if vh.native("ENTITY::IS_ENTITY_UPRIGHT", d.ent, 25.0) == false then
    vh.native("ENTITY::SET_ENTITY_ROTATION", d.ent, { x = 0, y = 0, z = 0 }, 0, true)
  end
end

local function stopTimers(d)
  if d.hoverTimer then vh.cancel(d.hoverTimer) d.hoverTimer = nil end
  if d.fireTimer  then vh.cancel(d.fireTimer)  d.fireTimer  = nil end
  if d.scanTimer  then vh.cancel(d.scanTimer)  d.scanTimer  = nil end
end

-- Un tick qui lève une erreur (handle périmé, valeur nil imprévue…) ne doit
-- pas couper le mod (ViceLua le désactiverait) : chaque tick est protégé, et
-- un drone dont les ticks échouent en série est retiré tout seul.
local function protect(fn, d)
  return function()
    local ok = pcall(fn, d)
    if ok then
      d.errs = 0
    else
      d.errs = (d.errs or 0) + 1
      if d.errs >= 20 then
        vh.notify(t("drone_removed_err"))
        removeDrone(d)
      end
    end
  end
end

local function startTimers(d)
  stopTimers(d)
  d.hoverTimer = vh.every(100,    protect(hoverTick, d))
  d.fireTimer  = vh.every(FIRE_MS, protect(fireTick, d))
  d.scanTimer  = vh.every(SCAN_MS, protect(scanTick, d))
end

-- --- Mode clear all ---------------------------------------------------------------
-- Chaque drone supprime les PNJ vivants à vue dans son rayon (civils compris).
-- SET_ENTITY_HEALTH(ped, 0, nil, false, false) : forme documentée officiellement
-- par ViceHook. Limite de CLEAR_MAX par vague pour ne pas bloquer le script.
local function clearAllTick()
  if not clearAllOn or #drones == 0 then return end
  local me = vh.native("PLAYER::PLAYER_PED_ID")
  for _, d in ipairs(drones) do
    -- Pas de goto/label : la version de Lua de ViceHook n'est pas confirmée.
    if exists(d.ent) then
      local dPos = vh.native("ENTITY::GET_ENTITY_COORDS", d.ent, true)
      if dPos then
        local killed = 0
        local peds = vh.nearby("ped", dPos, RANGE)
        if peds then
          for _, ped in ipairs(peds) do
            if killed >= CLEAR_MAX then break end
            if ped ~= me and alive(ped) then
              local pPos = vh.native("ENTITY::GET_ENTITY_COORDS", ped, true)
              if pPos and dist3(pPos, dPos) <= RANGE
                and vh.native("ENTITY::HAS_ENTITY_CLEAR_LOS_TO_ENTITY", d.ent, ped, false, false) then
                pcall(vh.native, "ENTITY::SET_ENTITY_HEALTH", ped, 0, nil, false, false)
                killed = killed + 1
              end
            end
          end
        end
      end
    end
  end
end

local function setClearAll(on)
  if on == clearAllOn then return end
  clearAllOn = on
  if on then
    clearErrs = 0
    clearTimer = vh.every(CLEAR_MS, function()
      local ok = pcall(clearAllTick)
      if ok then
        clearErrs = 0
      else
        clearErrs = clearErrs + 1
        if clearErrs >= 20 then
          clearAllOn = false
          if clearTimer then vh.cancel(clearTimer) clearTimer = nil end
          vh.notify(t("clearall_stopped_err"))
        end
      end
    end)
    vh.notify(t("clearall_on"))
  else
    if clearTimer then vh.cancel(clearTimer) clearTimer = nil end
    vh.notify(t("clearall_off"))
  end
end

-- --- Mode balayage ----------------------------------------------------------------
-- Active/désactive la patrouille circulaire. Le centre est la position du
-- joueur à l'activation ; les drones se décalent les uns des autres sur le
-- cercle. À la désactivation, chaque drone stationne à sa position actuelle.
local function setPatrol(on)
  if on and #drones == 0 then
    vh.notify(t("patrol_none"))
    return
  end
  if on == patrolOn then return end
  if on then
    local me = vh.native("PLAYER::PLAYER_PED_ID")
    local pos = me and vh.native("ENTITY::GET_ENTITY_COORDS", me, true)
    if not pos then
      vh.notify(t("patrol_noplayer"))
      return
    end
    patrolOn = true
    local n = #drones
    for i, d in ipairs(drones) do
      d.center = { x = pos.x, y = pos.y }
      d.patrolAngle = (i - 1) * (2 * math.pi / n)
      d.patrolDir = 1
    end
    vh.notify(t("patrol_on", math.floor(PATROL_RADIUS)))
  else
    patrolOn = false
    for _, d in ipairs(drones) do
      d.center = nil
      -- Stationnement à la position actuelle du drone.
      local pos = exists(d.ent) and vh.native("ENTITY::GET_ENTITY_COORDS", d.ent, true)
      if pos then d.anchor = { x = pos.x, y = pos.y, z = pos.z } end
    end
    vh.notify(t("patrol_off"))
  end
end

-- --- Mode protection --------------------------------------------------------------
-- Les drones reviennent au-dessus du joueur et se placent en formation autour
-- de lui (le suivi et la formation sont gérés par hoverTick). Ils engagent
-- toute personne hostile ou armée à portée. Second appel : stationnement à
-- la position actuelle. Mutuellement exclusif avec le mode repère.

--- Active, commute ou désactive le mode protection.
--- level : "def" (hostiles et armés uniquement) ou "all" (tout PNJ vivant).
--- Réactiver le même niveau le désactive (stationnement) ; en activer l'autre
--- commute à la volée sans quitter la formation.
local function toggleProtect(level)
  if protectOn and protectLevel == level then
    -- Second appel : stationnement à la position actuelle.
    protectOn = false
    protectLevel = nil
    for _, d in ipairs(drones) do
      local pos = exists(d.ent) and vh.native("ENTITY::GET_ENTITY_COORDS", d.ent, true)
      if pos then d.anchor = { x = pos.x, y = pos.y, z = pos.z } end
    end
    vh.notify(t("protect_off"))
    return
  end
  if #drones == 0 then
    vh.notify(t("protect_none"))
    return
  end
  -- Exclusivité avec le repère : le marker n'a plus de sens en formation.
  if zoneActive then
    zoneActive = false
    zonePos = nil
    for _, d in ipairs(drones) do
      if d.homeAnchor then d.anchor = d.homeAnchor d.homeAnchor = nil end
      d.zoneHold = nil
    end
  end
  protectOn = true
  protectLevel = level
  if level == "all" then
    vh.notify(t("protect_all_on"))
  else
    vh.notify(t("protect_on"))
  end
end

-- --- Mode attaque au repère ---------------------------------------------------------
-- Les drones attaquent au marker posé par le joueur sur la carte : rayon de
-- ZONE_RADIUS m autour du repère, avec la même intelligence (esquive, veille
-- d'altitude, poursuite en clear all). Second appel : retour aux positions
-- d'origine. Mutuellement exclusif avec le mode protection.

--- Position du repère (waypoint) posé sur la carte, ou nil.
--- MAP::_GET_WAYPOINT_COORDS est une native de niveau « guide » (signature
--- non corroborée en jeu) : appel protégé, résultat validé (nombres, pas de
--- NaN). En cas d'échec, le mode refuse de s'activer avec un message clair.
local function getWaypoint()
  local okA, act = pcall(vh.native, "HUD::IS_WAYPOINT_ACTIVE")
  if not okA or act ~= true then return nil end
  local okC, c = pcall(vh.native, "MAP::_GET_WAYPOINT_COORDS")
  if okC and type(c) == "table"
    and type(c.x) == "number" and c.x == c.x
    and type(c.y) == "number" and c.y == c.y then
    local z = (type(c.z) == "number" and c.z == c.z) and c.z or 0.0
    return { x = c.x, y = c.y, z = z }
  end
  return nil
end

--- Point de retenue d'un drone au-dessus du repère : sol sondé + ALTITUDE.
--- La sonde peut manquer loin du joueur (collision du monde limitée) ; le
--- repli est la hauteur du marker elle-même.
local function computeZoneHold()
  if not zonePos then return nil end
  local gz = zonePos.z
  if vh.raycast then
    local g = vh.raycast({ x = zonePos.x, y = zonePos.y, z = zonePos.z + 500.0 },
                         { x = zonePos.x, y = zonePos.y, z = zonePos.z - 500.0 })
    if g and g.pos then gz = g.pos.z end
  end
  return { x = zonePos.x, y = zonePos.y, z = gz + ALTITUDE }
end

--- Active/désactive le mode attaque au repère.
local function toggleZone()
  if zoneActive then
    -- Rappel : retour aux positions d'origine.
    zoneActive = false
    zonePos = nil
    for _, d in ipairs(drones) do
      if d.homeAnchor then d.anchor = d.homeAnchor d.homeAnchor = nil end
      d.zoneHold = nil
    end
    vh.notify(t("zone_off"))
    return
  end
  if #drones == 0 then
    vh.notify(t("zone_none"))
    return
  end
  local wp = getWaypoint()
  if not wp then
    vh.notify(t("zone_nowaypoint"))
    return
  end
  -- Exclusivité avec la protection : les deux modes se disputent les ancre.
  if protectOn then
    protectOn = false
  end
  zoneActive = true
  zonePos = { x = wp.x, y = wp.y, z = wp.z }
  for _, d in ipairs(drones) do
    d.zoneHold = computeZoneHold()
    if d.zoneHold then
      d.homeAnchor = d.anchor
      d.anchor = d.zoneHold
    end
  end
  vh.notify(t("zone_on", math.floor(ZONE_RADIUS)))
end

-- --- Déploiement et rappel ----------------------------------------------------------

removeDrone = function(d)
  -- Nettoyage des marqueurs mini-map (drone + PNJ marqués).
  if d.mapMark then delMark(d.mapMark) d.mapMark = nil end
  for _, m in ipairs(d.marked or {}) do delMark(m.id) end
  d.marked = nil
  if d.gun ~= nil then
    if exists(d.gun) then vh.delete_entity(d.gun) end
    d.gun = nil
  end
  if exists(d.ent) then vh.delete_entity(d.ent) end
  stopTimers(d)
  d.target = nil
  for i, v in ipairs(drones) do
    if v == d then table.remove(drones, i) return end
  end
end

--- Rappelle le dernier drone déployé. Renvoie le nombre supprimé (0 ou 1).
local function removeLastDrone()
  local d = drones[#drones]
  if not d then return 0 end
  removeDrone(d)
  return 1
end

--- Rappelle tous les drones. Renvoie le nombre supprimé.
local function removeAllDrones()
  local n = #drones
  for i = #drones, 1, -1 do
    removeDrone(drones[i])
  end
  return n
end

--- Secours « arme visible » : un PNJ auxiliaire, briefé avec la collection
--- d'armes SMG, lâche son arme ; celle-ci est reprise sous le drone, rendue
--- non ramassable, puis fixée. Le PNJ est supprimé aussitôt.
--- Renvoie true si une arme visible a été fixée sous le drone.
--- Chaque native risquée est protégée par pcall : en cas d'échec, le module
--- continue sans arme visible (tirs scriptés inchangés).
local function tryDropGun(d)
  -- spawn_ped attend la clé 64 bits du modèle, pas son nom.
  local hkey = vh.find_model(HELPER_PED_MODEL)
  if not hkey then return false end
  local helper = vh.spawn_ped(hkey,
    { x = d.anchor.x + 2.0, y = d.anchor.y, z = d.anchor.z }, 0.0)
  if not helper then return false end
  vh.entity_owner(helper, OWNER_TAG)

  local armed = pcall(vh.native, "WEAPON::_GIVE_WEAPON_COLLECTION_TO_PED",
    helper, LO_SMG, REASON_LOADOUT)
  local dropped
  if armed then
    local okDrop, ent = pcall(vh.native, "WEAPON::MAKE_PED_DROP_WEAPON",
      helper, true, 0, false, false)
    if okDrop and ent then dropped = ent end
  end

  -- Le PNJ a servi : on le retire avant qu'il ne fasse autre chose.
  if exists(helper) then vh.delete_entity(helper) end

  if not dropped or not exists(dropped) then return false end

  vh.entity_owner(dropped, OWNER_TAG)
  vh.native("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", dropped, true, true)
  -- Si c'est un ramassable, empêcher le joueur de le prendre.
  pcall(vh.native, "OBJECT::SET_PICKUP_NOT_LOOTABLE", dropped, true)

  -- Reprendre l'arme sous le drone, puis la fixer (elle suivra ses pivots).
  local at = vh.native("ENTITY::GET_ENTITY_COORDS", d.ent, true)
  if at then
    vh.native("ENTITY::SET_ENTITY_COORDS_NO_OFFSET", dropped,
      { x = at.x, y = at.y, z = at.z - GUN_DROP }, true, true, true, 0.0)
  end
  local okAttach = pcall(vh.native, "ENTITY::ATTACH_ENTITY_TO_ENTITY",
    dropped, d.ent, 0,
    { x = 0.0, y = 0.0, z = -GUN_DROP }, { x = 0.0, y = 0.0, z = 0.0 },
    false, false, false, false, 0)
  if okAttach then
    d.gun = dropped
    return true
  end
  -- Fixation refusée : retirer l'arme plutôt que de la laisser par terre.
  if exists(dropped) then vh.delete_entity(dropped) end
  return false
end

--- Déploie un drone au-dessus du joueur, ALTITUDE m au-dessus du sol.
--- Refuse si MAX_DRONES sont déjà en place.
local function deployInner()
  local state, why = vh.game_state()
  if state and not state.free then
    return vh.notify(t("not_now", tostring(why)))
  end
  if #drones >= MAX_DRONES then
    return vh.notify(t("max_drones", MAX_DRONES))
  end
  local me = vh.native("PLAYER::PLAYER_PED_ID")
  local pos = me and vh.native("ENTITY::GET_ENTITY_COORDS", me, true)
  if not pos then return vh.notify(t("no_player")) end

  local key = vh.find_model(DRONE_MODEL)
  if not key then return vh.notify(t("model_missing", DRONE_MODEL)) end

  -- Sol sous le joueur, puis ALTITUDE au-dessus. Le second drone est décalé
  -- horizontalement pour ne pas apparaître dans le premier.
  local groundH = vh.native("ENTITY::GET_ENTITY_HEIGHT_ABOVE_GROUND", me, false) or 0.0
  local ax, ay = pos.x, pos.y
  if #drones > 0 then
    local ang = math.rad(math.random(0, 359))
    ax = ax + math.cos(ang) * SECOND_OFFSET
    ay = ay + math.sin(ang) * SECOND_OFFSET
  end
  local anchor = { x = ax, y = ay, z = (pos.z - groundH) + ALTITUDE }

  local ent = vh.spawn_vehicle(key, anchor, 0.0) -- attend quelques images
  if not ent then return vh.notify(t("spawn_refused", DRONE_MODEL)) end

  local d = { ent = ent, gun = nil, anchor = anchor, homeAnchor = nil,
              zoneHold = nil, target = nil, huntTarget = nil, mapMark = nil,
              marked = nil, center = nil, patrolAngle = nil,
              hoverTimer = nil, fireTimer = nil, scanTimer = nil }
  drones[#drones + 1] = d

  vh.entity_owner(ent, OWNER_TAG)
  vh.native("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", ent, true, true)
  if INVINCIBLE then
    vh.native("ENTITY::SET_ENTITY_INVINCIBLE", ent, true)
  end
  -- Stationnement : pas de gravité, moteur allumé (son des rotors).
  vh.native("VEHICLE::SET_VEHICLE_GRAVITY", ent, false)
  vh.native("ENTITY::SET_ENTITY_HAS_GRAVITY", ent, false)
  vh.native("VEHICLE::SET_VEHICLE_ENGINE_ON", ent, true, true, false)

  -- Visible sur la mini-map : marqueur qui suit le drone.
  d.mapMark = addMark(ent, "light_blue")

  -- Si le balayage est déjà actif, le nouveau drone rejoint la patrouille.
  if patrolOn then
    d.center = { x = pos.x, y = pos.y }
    d.patrolAngle = math.random(0, 628) / 100.0
    d.patrolDir = 1
  end

  -- Si le mode repère est déjà actif, le nouveau drone rejoint la zone.
  if zoneActive then
    d.zoneHold = computeZoneHold()
    if d.zoneHold then
      d.homeAnchor = d.anchor
      d.anchor = d.zoneHold
    end
  end
  -- (Le mode protection n'a pas de traitement spécial au déploiement :
  -- hoverTick place immédiatement le nouveau drone en formation.)

  -- Arme visible fixée sous le drone : premier modèle connu du jeu dans la
  -- liste GUN_MODELS. Si aucun n'existe, le drone reste sans arme visible
  -- (les tirs scriptés partent de MUZZLE_DROP sous le drone).
  for _, gname in ipairs(GUN_MODELS) do
    local gkey = vh.find_model(gname)
    if gkey then
      d.gun = vh.spawn_object(gkey,
        { x = anchor.x, y = anchor.y, z = anchor.z - GUN_DROP }, 0.0)
      if d.gun then
        vh.entity_owner(d.gun, OWNER_TAG)
        vh.native("ENTITY::SET_ENTITY_AS_MISSION_ENTITY", d.gun, true, true)
        vh.native("ENTITY::SET_ENTITY_INVINCIBLE", d.gun, true)
        -- Fixée sous le drone, sans collision avec le décor ; elle suit le
        -- drone quand il pivote vers la cible. En cas de refus, l'objet est
        -- retiré et le secours « PNJ auxiliaire » prend le relais.
        local okAttach = pcall(vh.native, "ENTITY::ATTACH_ENTITY_TO_ENTITY",
          d.gun, ent, 0,
          { x = 0.0, y = 0.0, z = -GUN_DROP }, { x = 0.0, y = 0.0, z = 0.0 },
          false, false, false, false, 0)
        if okAttach then
          break
        end
        if exists(d.gun) then vh.delete_entity(d.gun) end
        d.gun = nil
      end
    end
  end

  -- Si aucun modèle d'arme n'a pu être fixé, tenter le secours « PNJ
  -- auxiliaire » ; à défaut, le drone tire sans arme visible. Le secours
  -- est protégé : une erreur interne ne doit pas couper le mod.
  if d.gun == nil then
    local okSecours = pcall(tryDropGun, d)
    if not okSecours or d.gun == nil then
      vh.notify(t("no_gun_model"))
    end
  end

  startTimers(d)
  vh.notify(t("deployed", #drones, MAX_DRONES, math.floor(RANGE)))
end

-- Une erreur imprévue pendant le déploiement ne doit pas couper le mod :
-- elle est signalée, sans arrêter le script.
local function deploy()
  local ok, err = pcall(deployInner)
  if not ok then
    vh.notify(t("deploy_err", tostring(err)))
  end
end

-- --- Menu « Leseize » ----------------------------------------------------------------
-- Ouvert/fermé par la touche d'ouverture (F3 par défaut, configurable dans
-- le menu) ; navigation avec le D-pad de la manette ou les flèches Haut/Bas
-- du clavier ; validation avec A ou Entrée/Espace ; fermeture avec B ou
-- Retour. Les états des modes sont relus à chaque affichage (table figée,
-- actions et bascules dynamiques).

-- --- Langues / i18n ------------------------------------------------------------------
-- Textes du mod en 7 langues ; le français est la langue par défaut. Le choix
-- du joueur est mémorisé dans config.ini ([menu] clé lang) et survit aux
-- redémarrages et aux mises à jour du mod.
local LANGUAGES = { "fr", "en", "tr", "de", "es", "ar", "ru" }
-- Noms affichés dans la langue elle-même (même ordre que LANGUAGES).
local LANG_NAMES = {
  fr = "Français", en = "English", tr = "Türkçe", de = "Deutsch",
  es = "Español", ar = "العربية", ru = "Русский",
}

local TXT = {
  fr = {
    mod_sub = "Mod drone",
    drone_lost = "Un drone a disparu : protection réduite",
    drone_removed_err = "Drone retiré : erreurs répétées",
    clearall_stopped_err = "Clear all arrêté : erreurs répétées",
    clearall_on = "Clear all ACTIVÉ : les drones traquent les cibles de leur zone (civils compris)",
    clearall_off = "Clear all désactivé",
    patrol_none = "Balayage : déploie au moins un drone d'abord",
    patrol_noplayer = "Balayage impossible : joueur introuvable",
    patrol_on = "Balayage activé : patrouille en cercle (rayon %s m) — hostiles/armés marqués sur la mini-map",
    patrol_off = "Balayage désactivé : stationnement sur place",
    protect_off = "Mode protection désactivé : stationnement sur place",
    protect_none = "Mode protection : déploie au moins un drone d'abord",
    protect_all_on = "Protection TOTALE : les drones te suivent et attaquent tout PNJ",
    protect_on = "Mode protection : les drones te suivent (hostiles et armés)",
    zone_off = "Attaque au repère désactivée — retour aux positions d'origine",
    zone_none = "Attaque au repère : déploie au moins un drone d'abord",
    zone_nowaypoint = "Repère introuvable — pose un marker sur la carte, puis réessaie",
    zone_on = "Attaque au repère ACTIVÉE : %s m autour du marker",
    not_now = "Pas maintenant : %s",
    max_drones = "%s drones au maximum — D-pad bas + B pour en rappeler",
    no_player = "Joueur introuvable",
    model_missing = "Modèle « %s » introuvable",
    spawn_refused = "Le jeu a refusé le modèle %s",
    no_gun_model = "Aucun modèle d'arme trouvé : tirs scriptés sans arme visible",
    deployed = "Drone déployé (%s/%s) — protection dans %s m",
    deploy_err = "Déploiement interrompu (erreur interne) : %s",
    no_active = "Aucun drone actif",
    all_recalled = "Tous les drones rappelés",
    recalled_one = "Drone rappelé",
    remaining = "Drone rappelé — %s restant(s)",
    recalled_n = "%s drone(s) rappelé(s)",
    drones_en_place = "%s drone(s) en place",
    status_firing = "Drones : tir sur cible hostile (%s)",
    status_inplace = "Drone(s) en place : %s/%s",
    tag_scan = "BALAYAGE",
    tag_clear = "CLEAR ALL",
    tag_prot_all = "PROTECTION TOTALE",
    tag_prot = "PROTECTION",
    tag_zone = "REPÈRE",
    st_firing_menu = "cible hostile en cours d'élimination",
    st_firing_page = "cible hostile en train d'être touchée",
    st_noclose = "aucune cible dans %s m",
    st_scan_short = "balayage",
    st_scan_long = "balayage actif",
    st_clear_short = "clear all",
    st_clear_long = "clear all actif",
    st_prot_all = "protection totale",
    st_prot = "protection",
    st_zone = "attaque au repère",
    menu_deploy = "Déployer un drone",
    menu_recall = "Rappeler un drone",
    menu_recall_all = "Rappeler tous les drones",
    menu_scan = "Balayage",
    menu_clearall = "Clear all (civils compris)",
    menu_protect_def = "Protection : hostiles et armés",
    menu_protect_all = "Protection : tout le monde",
    menu_waypoint = "Attaque au repère",
    menu_key = "Touche d'ouverture du menu",
    menu_status = "Statut",
    menu_language = "Langue du mod",
    page_scan = "Balayage : activer / désactiver",
    page_clearall = "Clear all : activer / désactiver (civils compris)",
    page_prot_def = "Protection : suivre (hostiles et armés)",
    page_prot_all = "Protection : suivre (tout le monde)",
    page_zone = "Attaque au repère : marker de la carte",
    page_key = "Changer la touche d'ouverture du menu",
    footer_nav = "Haut/Bas : naviguer",
    footer_validate = "A/Entrée : valider",
    footer_close_key = "%s ou B : fermer",
    capture_title = "Nouvelle touche d'ouverture",
    capture_hint = "Appuie sur la touche désirée",
    capture_current = "Actuelle : %s",
    capture_cancel = "B ou Retour : annuler",
    key_reserved = "Touche « %s » réservée (F13, F14, F15)",
    key_unassignable = "Touche non attributable (ex. bouton de manette)",
    key_set = "Touche d'ouverture du menu : %s",
    key_not_saved = "Touche « %s » active, mais non mémorisée (%s)",
    key_unknown = "Touche « %s » non reconnue — retour à F3",
    key_save_failed = "Impossible d'enregistrer la touche d'ouverture du menu",
    capture_unavailable = "Attribution de touche indisponible (vh.on_key manquant)",
    lang_not_saved = "Langue : %s — mais non mémorisée (%s)",
  },
  en = {
    mod_sub = "Drone mod",
    drone_lost = "A drone was lost: protection reduced",
    drone_removed_err = "Drone removed: repeated errors",
    clearall_stopped_err = "Clear all stopped: repeated errors",
    clearall_on = "Clear all ON: drones hunt targets in their sector (civilians included)",
    clearall_off = "Clear all disabled",
    patrol_none = "Scan: deploy at least one drone first",
    patrol_noplayer = "Scan impossible: player not found",
    patrol_on = "Scan ON: circling patrol (radius %s m) — hostiles/armed marked on the mini-map",
    patrol_off = "Scan OFF: holding position",
    protect_off = "Protection mode disabled: holding position",
    protect_none = "Protection mode: deploy at least one drone first",
    protect_all_on = "FULL protection: drones follow you and attack any NPC",
    protect_on = "Protection mode: drones follow you (hostiles and armed)",
    zone_off = "Waypoint attack disabled — back to original positions",
    zone_none = "Waypoint attack: deploy at least one drone first",
    zone_nowaypoint = "Waypoint not found — set a marker on the map, then try again",
    zone_on = "Waypoint attack ON: %s m around the marker",
    not_now = "Not now: %s",
    max_drones = "%s drones max — D-pad down + B to recall",
    no_player = "Player not found",
    model_missing = "Model \"%s\" not found",
    spawn_refused = "The game refused the %s model",
    no_gun_model = "No weapon model found: scripted shots without a visible gun",
    deployed = "Drone deployed (%s/%s) — protection within %s m",
    deploy_err = "Deployment interrupted (internal error): %s",
    no_active = "No active drone",
    all_recalled = "All drones recalled",
    recalled_one = "Drone recalled",
    remaining = "Drone recalled — %s remaining",
    recalled_n = "%s drone(s) recalled",
    drones_en_place = "%s drone(s) in position",
    status_firing = "Drones: firing at hostile target (%s)",
    status_inplace = "Drone(s) in position: %s/%s",
    tag_scan = "SCAN",
    tag_clear = "CLEAR ALL",
    tag_prot_all = "FULL PROTECTION",
    tag_prot = "PROTECTION",
    tag_zone = "WAYPOINT",
    st_firing_menu = "hostile target being eliminated",
    st_firing_page = "hostile target being hit",
    st_noclose = "no target within %s m",
    st_scan_short = "scan",
    st_scan_long = "scan active",
    st_clear_short = "clear all",
    st_clear_long = "clear all active",
    st_prot_all = "full protection",
    st_prot = "protection",
    st_zone = "waypoint attack",
    menu_deploy = "Deploy a drone",
    menu_recall = "Recall a drone",
    menu_recall_all = "Recall all drones",
    menu_scan = "Scan",
    menu_clearall = "Clear all (civilians included)",
    menu_protect_def = "Protection: hostiles and armed",
    menu_protect_all = "Protection: everyone",
    menu_waypoint = "Waypoint attack",
    menu_key = "Menu opening key",
    menu_status = "Status",
    menu_language = "Mod language",
    page_scan = "Scan: toggle",
    page_clearall = "Clear all: toggle (civilians included)",
    page_prot_def = "Protection: follow (hostiles and armed)",
    page_prot_all = "Protection: follow (everyone)",
    page_zone = "Waypoint attack: map marker",
    page_key = "Change the menu opening key",
    footer_nav = "Up/Down: navigate",
    footer_validate = "A/Enter: select",
    footer_close_key = "%s or B: close",
    capture_title = "New opening key",
    capture_hint = "Press the desired key",
    capture_current = "Current: %s",
    capture_cancel = "B or Back: cancel",
    key_reserved = "Key %s is reserved (F13, F14, F15)",
    key_unassignable = "Key cannot be assigned (e.g. gamepad button)",
    key_set = "Menu opening key: %s",
    key_not_saved = "Key %s active but not saved (%s)",
    key_unknown = "Key %s not recognized — back to F3",
    key_save_failed = "Cannot save the menu opening key",
    capture_unavailable = "Key assignment unavailable (vh.on_key missing)",
    lang_not_saved = "Language: %s — but not saved (%s)",
  },
  tr = {
    mod_sub = "Drone modu",
    drone_lost = "Bir drone kaybedildi: koruma azaltıldı",
    drone_removed_err = "Drone kaldırıldı: tekrarlanan hatalar",
    clearall_stopped_err = "Clear all durduruldu: tekrarlanan hatalar",
    clearall_on = "Clear all AÇIK: dronlar bölgedeki hedefleri avlıyor (siviler dahil)",
    clearall_off = "Clear all kapatıldı",
    patrol_none = "Tarama: önce en az bir drone konuşlandırın",
    patrol_noplayer = "Tarama yapılamıyor: oyuncu bulunamadı",
    patrol_on = "Tarama AÇIK: halka halinde devriye (yarıçap %s m) — düşmanlar/silahlılar mini haritada işaretlendi",
    patrol_off = "Tarama kapatıldı: yerinde beklemeye dönüldü",
    protect_off = "Koruma modu kapatıldı: yerinde beklemeye dönüldü",
    protect_none = "Koruma modu: önce en az bir drone konuşlandırın",
    protect_all_on = "TAM koruma: dronlar seni takip eder ve her PNJ'ye saldırır",
    protect_on = "Koruma modu: dronlar seni takip eder (düşmanlar ve silahlılar)",
    zone_off = "İşaret noktası saldırısı kapatıldı — orijinal konumlara dönüldü",
    zone_none = "İşaret noktası saldırısı: önce en az bir drone konuşlandırın",
    zone_nowaypoint = "İşaret noktası bulunamadı — haritaya bir işaret koyun, sonra tekrar deneyin",
    zone_on = "İşaret noktası saldırısı AÇIK: işaretin etrafında %s m",
    not_now = "Şimdi değil: %s",
    max_drones = "En fazla %s drone — geri çağırmak için D-pad aşağı + B",
    no_player = "Oyuncu bulunamadı",
    model_missing = "%s modeli bulunamadı",
    spawn_refused = "Oyun %s modelini reddetti",
    no_gun_model = "Silah modeli bulunamadı: görünür silahlı olmayan betik atışları",
    deployed = "Drone konuşlandırıldı (%s/%s) — %s m içinde koruma",
    deploy_err = "Konuşlandırma kesintiye uğradı (iç hata): %s",
    no_active = "Etkin drone yok",
    all_recalled = "Tüm dronlar geri çağrıldı",
    recalled_one = "Drone geri çağrıldı",
    remaining = "Drone geri çağrıldı — %s kaldı",
    recalled_n = "%s drone geri çağrıldı",
    drones_en_place = "%s drone görevde",
    status_firing = "Dronlar: düşman hedefe ateş ediyor (%s)",
    status_inplace = "Görevdeki drone(lar): %s/%s",
    tag_scan = "TARAMA",
    tag_clear = "CLEAR ALL",
    tag_prot_all = "TAM KORUMA",
    tag_prot = "KORUMA",
    tag_zone = "İŞARET",
    st_firing_menu = "düşman hedef yok ediliyor",
    st_firing_page = "düşman hedefe isabet ediyor",
    st_noclose = "%s m içinde hedef yok",
    st_scan_short = "tarama",
    st_scan_long = "tarama etkin",
    st_clear_short = "clear all",
    st_clear_long = "clear all etkin",
    st_prot_all = "tam koruma",
    st_prot = "koruma",
    st_zone = "işaret noktası saldırısı",
    menu_deploy = "Drone konuşlandır",
    menu_recall = "Drone geri çağır",
    menu_recall_all = "Tüm dronları geri çağır",
    menu_scan = "Tarama",
    menu_clearall = "Clear all (siviler dahil)",
    menu_protect_def = "Koruma: düşmanlar ve silahlılar",
    menu_protect_all = "Koruma: herkes",
    menu_waypoint = "İşaret noktası saldırısı",
    menu_key = "Menü açma tuşu",
    menu_status = "Durum",
    menu_language = "Mod dili",
    page_scan = "Tarama: aç / kapat",
    page_clearall = "Clear all: aç / kapat (siviler dahil)",
    page_prot_def = "Koruma: takip et (düşmanlar ve silahlılar)",
    page_prot_all = "Koruma: takip et (herkes)",
    page_zone = "İşaret noktası saldırısı: harita işareti",
    page_key = "Menü açma tuşunu değiştir",
    footer_nav = "Yukarı/Aşağı: gezinme",
    footer_validate = "A/Enter: onay",
    footer_close_key = "%s veya B: kapat",
    capture_title = "Yeni açma tuşu",
    capture_hint = "İstediğiniz tuşa basın",
    capture_current = "Geçerli: %s",
    capture_cancel = "B veya Geri: iptal",
    key_reserved = "%s tuşu ayrılmış (F13, F14, F15)",
    key_unassignable = "Tuş atanamıyor (örn. gamepad düğmesi)",
    key_set = "Menü açma tuşu: %s",
    key_not_saved = "%s tuşu etkin ama kaydedilmedi (%s)",
    key_unknown = "%s tuşu tanınmadı — F3'e dönüldü",
    key_save_failed = "Menü açma tuşu kaydedilemedi",
    capture_unavailable = "Tuş atama kullanılamıyor (vh.on_key yok)",
    lang_not_saved = "Dil: %s — ama kaydedilmedi (%s)",
  },
  de = {
    mod_sub = "Drohnen-Mod",
    drone_lost = "Eine Drohne ist verloren: Schutz reduziert",
    drone_removed_err = "Drohne entfernt: wiederholte Fehler",
    clearall_stopped_err = "Clear all gestoppt: wiederholte Fehler",
    clearall_on = "Clear all AKTIV: Drohnen jagen Ziele in ihrem Sektor (Zivilisten inbegriffen)",
    clearall_off = "Clear all deaktiviert",
    patrol_none = "Scan: zuerst mindestens eine Drohne deployen",
    patrol_noplayer = "Scan nicht möglich: Spieler nicht gefunden",
    patrol_on = "Scan AKTIV: kreisende Patrouille (Radius %s m) — Feinde/Bewaffnete auf der Minimap markiert",
    patrol_off = "Scan deaktiviert: Position halten",
    protect_off = "Schutzmodus deaktiviert: Position halten",
    protect_none = "Schutzmodus: zuerst mindestens eine Drohne deployen",
    protect_all_on = "VOLLER Schutz: Drohnen folgen dir und greifen jeden NPC an",
    protect_on = "Schutzmodus: Drohnen folgen dir (Feinde und Bewaffnete)",
    zone_off = "Wegpunkt-Angriff deaktiviert — Rückkehr zu den Ausgangspositionen",
    zone_none = "Wegpunkt-Angriff: zuerst mindestens eine Drohne deployen",
    zone_nowaypoint = "Wegpunkt nicht gefunden — setze einen Marker auf der Karte, dann erneut versuchen",
    zone_on = "Wegpunkt-Angriff AKTIV: %s m um den Marker",
    not_now = "Jetzt nicht: %s",
    max_drones = "Maximal %s Drohnen — D-pad unten + B zum Abrufen",
    no_player = "Spieler nicht gefunden",
    model_missing = "Modell „%s“ nicht gefunden",
    spawn_refused = "Das Spiel hat das Modell %s abgelehnt",
    no_gun_model = "Kein Waffenmodell gefunden: gescriptete Schüsse ohne sichtbare Waffe",
    deployed = "Drohne deployt (%s/%s) — Schutz in %s m",
    deploy_err = "Deployment unterbrochen (interner Fehler): %s",
    no_active = "Keine aktive Drohne",
    all_recalled = "Alle Drohnen abgerufen",
    recalled_one = "Drohne abgerufen",
    remaining = "Drohne abgerufen — %s übrig",
    recalled_n = "%s Drohne(n) abgerufen",
    drones_en_place = "%s Drohne(n) im Einsatz",
    status_firing = "Drohnen: Feuer auf feindliches Ziel (%s)",
    status_inplace = "Drohnen im Einsatz: %s/%s",
    tag_scan = "SCAN",
    tag_clear = "CLEAR ALL",
    tag_prot_all = "VOLLER SCHUTZ",
    tag_prot = "SCHUTZ",
    tag_zone = "WEGPUNKT",
    st_firing_menu = "feindliches Ziel wird eliminiert",
    st_firing_page = "feindliches Ziel wird getroffen",
    st_noclose = "kein Ziel in %s m",
    st_scan_short = "scan",
    st_scan_long = "scan aktiv",
    st_clear_short = "clear all",
    st_clear_long = "clear all aktiv",
    st_prot_all = "voller Schutz",
    st_prot = "schutz",
    st_zone = "wegpunkt-angriff",
    menu_deploy = "Drohne deployen",
    menu_recall = "Drohne abrufen",
    menu_recall_all = "Alle Drohnen abrufen",
    menu_scan = "Scan",
    menu_clearall = "Clear all (Zivilisten inbegriffen)",
    menu_protect_def = "Schutz: Feinde und Bewaffnete",
    menu_protect_all = "Schutz: jeder",
    menu_waypoint = "Wegpunkt-Angriff",
    menu_key = "Taste zum Öffnen des Menüs",
    menu_status = "Status",
    menu_language = "Sprache des Mods",
    page_scan = "Scan: ein / aus",
    page_clearall = "Clear all: ein / aus (Zivilisten inbegriffen)",
    page_prot_def = "Schutz: folgen (Feinde und Bewaffnete)",
    page_prot_all = "Schutz: folgen (jeder)",
    page_zone = "Wegpunkt-Angriff: Marker auf der Karte",
    page_key = "Taste zum Öffnen des Menüs ändern",
    footer_nav = "Hoch/Runter: navigieren",
    footer_validate = "A/Eingabe: bestätigen",
    footer_close_key = "%s oder B: schließen",
    capture_title = "Neue Öffnungstaste",
    capture_hint = "Drücke die gewünschte Taste",
    capture_current = "Aktuell: %s",
    capture_cancel = "B oder Zurück: abbrechen",
    key_reserved = "Taste „%s“ ist reserviert (F13, F14, F15)",
    key_unassignable = "Taste nicht zuweisbar (z. B. Gamepad-Taste)",
    key_set = "Taste zum Öffnen des Menüs: %s",
    key_not_saved = "Taste „%s“ aktiv, aber nicht gespeichert (%s)",
    key_unknown = "Taste „%s“ nicht erkannt — zurück zu F3",
    key_save_failed = "Taste zum Öffnen des Menüs konnte nicht gespeichert werden",
    capture_unavailable = "Tasenzuweisung nicht verfügbar (vh.on_key fehlt)",
    lang_not_saved = "Sprache: %s — aber nicht gespeichert (%s)",
  },
  es = {
    mod_sub = "Mod de drones",
    drone_lost = "Se perdió un dron: protección reducida",
    drone_removed_err = "Dron retirado: errores repetidos",
    clearall_stopped_err = "Clear all detenido: errores repetidos",
    clearall_on = "Clear all ACTIVADO: los drones cazan objetivos de su zona (civilistas incluidos)",
    clearall_off = "Clear all desactivado",
    patrol_none = "Barrido: despliega al menos un dron primero",
    patrol_noplayer = "Barrido imposible: jugador no encontrado",
    patrol_on = "Barrido ACTIVADO: patrulla circular (radio %s m) — hostiles/armados marcados en el minimapa",
    patrol_off = "Barrido desactivado: espera en el sitio",
    protect_off = "Modo protección desactivado: espera en el sitio",
    protect_none = "Modo protección: despliega al menos un dron primero",
    protect_all_on = "Protección TOTAL: los drones te siguen y atacan a cualquier PNJ",
    protect_on = "Modo protección: los drones te siguen (hostiles y armados)",
    zone_off = "Ataque al punto desactivado — vuelta a las posiciones originales",
    zone_none = "Ataque al punto: despliega al menos un dron primero",
    zone_nowaypoint = "Punto no encontrado — pon un marcador en el mapa, luego inténtalo de nuevo",
    zone_on = "Ataque al punto ACTIVADO: %s m alrededor del marcador",
    not_now = "Ahora no: %s",
    max_drones = "%s drones como máximo — D-pad abajo + B para recuperar",
    no_player = "Jugador no encontrado",
    model_missing = "Modelo «%s» no encontrado",
    spawn_refused = "El juego rechazó el modelo %s",
    no_gun_model = "No se encontró modelo de arma: disparos script sin arma visible",
    deployed = "Dron desplegado (%s/%s) — protección en %s m",
    deploy_err = "Despliegue interrumpido (error interno): %s",
    no_active = "Ningún dron activo",
    all_recalled = "Todos los drones recuperados",
    recalled_one = "Dron recuperado",
    remaining = "Dron recuperado — %s restante(s)",
    recalled_n = "%s dron(es) recuperado(s)",
    drones_en_place = "%s dron(es) en posición",
    status_firing = "Drones: disparando a objetivo hostil (%s)",
    status_inplace = "Dron(es) en posición: %s/%s",
    tag_scan = "BARRIDO",
    tag_clear = "CLEAR ALL",
    tag_prot_all = "PROTECCIÓN TOTAL",
    tag_prot = "PROTECCIÓN",
    tag_zone = "PUNTO",
    st_firing_menu = "objetivo hostil en eliminación",
    st_firing_page = "objetivo hostil siendo alcanzado",
    st_noclose = "ningún objetivo en %s m",
    st_scan_short = "barrido",
    st_scan_long = "barrido activo",
    st_clear_short = "clear all",
    st_clear_long = "clear all activo",
    st_prot_all = "protección total",
    st_prot = "protección",
    st_zone = "ataque al punto",
    menu_deploy = "Desplegar un dron",
    menu_recall = "Recuperar un dron",
    menu_recall_all = "Recuperar todos los drones",
    menu_scan = "Barrido",
    menu_clearall = "Clear all (civilistas incluidos)",
    menu_protect_def = "Protección: hostiles y armados",
    menu_protect_all = "Protección: todos",
    menu_waypoint = "Ataque al punto",
    menu_key = "Tecla de apertura del menú",
    menu_status = "Estado",
    menu_language = "Idioma del mod",
    page_scan = "Barrido: activar / desactivar",
    page_clearall = "Clear all: activar / desactivar (civilistas incluidos)",
    page_prot_def = "Protección: seguir (hostiles y armados)",
    page_prot_all = "Protección: seguir (todos)",
    page_zone = "Ataque al punto: marcador del mapa",
    page_key = "Cambiar la tecla de apertura del menú",
    footer_nav = "Arriba/Abajo: navegar",
    footer_validate = "A/Entrar: validar",
    footer_close_key = "%s o B: cerrar",
    capture_title = "Nueva tecla de apertura",
    capture_hint = "Pulsa la tecla deseada",
    capture_current = "Actual: %s",
    capture_cancel = "B o Atrás: cancelar",
    key_reserved = "La tecla «%s» está reservada (F13, F14, F15)",
    key_unassignable = "Tecla no asignable (p. ej. botón de mando)",
    key_set = "Tecla de apertura del menú: %s",
    key_not_saved = "Tecla «%s» activa, pero no guardada (%s)",
    key_unknown = "Tecla «%s» no reconocida — vuelta a F3",
    key_save_failed = "No se puede guardar la tecla de apertura del menú",
    capture_unavailable = "Asignación de tecla no disponible (vh.on_key falta)",
    lang_not_saved = "Idioma: %s — pero no guardado (%s)",
  },
  ar = {
    mod_sub = "مود الطائرات المسيّرة",
    drone_lost = "فقدت طائرة مسيّرة: الحماية مخفّضة",
    drone_removed_err = "أُزيلت طائرة مسيّرة: أخطاء متكررة",
    clearall_stopped_err = "توقف المسح الشامل: أخطاء متكررة",
    clearall_on = "المسح الشامل مفعّل: تتعقب الطائرات أهداف نطاقها (المدنيون ضمن ذلك)",
    clearall_off = "تم تعطيل المسح الشامل",
    patrol_none = "المسح: انشر طائرة مسيّرة واحدة على الأقل أولاً",
    patrol_noplayer = "المسح غير ممكن: لم يتم العثور على اللاعب",
    patrol_on = "المسح مفعّل: دورية دائرية (نصف قطر %s م) — المعادون/المسلحة معلّمة على الخريطة المصغرة",
    patrol_off = "تم تعطيل المسح: تثبيت في المكان",
    protect_off = "تم تعطيل وضع الحماية: تثبيت في المكان",
    protect_none = "وضع الحماية: انشر طائرة مسيّرة واحدة على الأقل أولاً",
    protect_all_on = "حماية كاملة: الطائرات تتبَعك وتهاجم أي شخصية غير لاعبة",
    protect_on = "وضع الحماية: الطائرات تتبَعك (المعادون والمسلحون)",
    zone_off = "تم تعطيل الهجوم على النقطة — العودة إلى المواضع الأصلية",
    zone_none = "الهجوم على النقطة: انشر طائرة مسيّرة واحدة على الأقل أولاً",
    zone_nowaypoint = "لم يتم العثور على النقطة — ضع علامة على الخريطة، ثم حاول مرة أخرى",
    zone_on = "الهجوم على النقطة مفعّل: %s م حول العلامة",
    not_now = "ليس الآن: %s",
    max_drones = "%s طائرات كحد أقصى — D-pad أسفل + B للاستدعاء",
    no_player = "لم يتم العثور على اللاعب",
    model_missing = "لم يتم العثور على النموذج %s",
    spawn_refused = "رفضت اللعبة النموذج %s",
    no_gun_model = "لم يتم العثور على نموذج سلاح: طلقات مبرمجة بدون سلاح مرئي",
    deployed = "نُشرت طائرة مسيّرة (%s/%s) — حماية في %s م",
    deploy_err = "انقطع النشر (خطأ داخلي): %s",
    no_active = "لا توجد طائرة مسيّرة نشطة",
    all_recalled = "تم استدعاء جميع الطائرات",
    recalled_one = "تم استدعاء طائرة مسيّرة",
    remaining = "تم استدعاء طائرة مسيّرة — %s متبقية",
    recalled_n = "تم استدعاء %s طائرة مسيّرة",
    drones_en_place = "%s طائرة مسيّرة في الموقع",
    status_firing = "الطائرات: إطلاق نار على هدف معادٍ (%s)",
    status_inplace = "طائرات في الموقع: %s/%s",
    tag_scan = "مسح",
    tag_clear = "مسح شامل",
    tag_prot_all = "حماية كاملة",
    tag_prot = "حماية",
    tag_zone = "نقطة",
    st_firing_menu = "هدف معادٍ قيد القضاء عليه",
    st_firing_page = "هدف معادٍ يتم إصابته",
    st_noclose = "لا يوجد هدف في %s م",
    st_scan_short = "مسح",
    st_scan_long = "مسح نشط",
    st_clear_short = "مسح شامل",
    st_clear_long = "مسح شامل نشط",
    st_prot_all = "حماية كاملة",
    st_prot = "حماية",
    st_zone = "هجوم على النقطة",
    menu_deploy = "نشر طائرة مسيّرة",
    menu_recall = "استدعاء طائرة مسيّرة",
    menu_recall_all = "استدعاء جميع الطائرات",
    menu_scan = "مسح",
    menu_clearall = "مسح شامل (المدنيون ضمن ذلك)",
    menu_protect_def = "الحماية: المعادون والمسلحون",
    menu_protect_all = "الحماية: الجميع",
    menu_waypoint = "الهجوم على النقطة",
    menu_key = "زر فتح القائمة",
    menu_status = "الحالة",
    menu_language = "لغة المود",
    page_scan = "مسح: تشغيل / إيقاف",
    page_clearall = "مسح شامل: تشغيل / إيقاف (المدنيون ضمن ذلك)",
    page_prot_def = "الحماية: متابعة (المعادون والمسلحون)",
    page_prot_all = "الحماية: متابعة (الجميع)",
    page_zone = "الهجوم على النقطة: علامة الخريطة",
    page_key = "تغيير زر فتح القائمة",
    footer_nav = "أعلى/أسفل: تنقل",
    footer_validate = "A/إدخال: تأكيد",
    footer_close_key = "%s أو B: إغلاق",
    capture_title = "زر فتح جديد",
    capture_hint = "اضغط الزر المطلوب",
    capture_current = "الحالي: %s",
    capture_cancel = "B أو رجوع: إلغاء",
    key_reserved = "الزر %s محجوز (F13، F14، F15)",
    key_unassignable = "لا يمكن تعيين الزر (مثل زر يد التحكم)",
    key_set = "زر فتح القائمة: %s",
    key_not_saved = "الزر %s فعّال لكن غير محفوظ (%s)",
    key_unknown = "الزر %s غير معروف — العودة إلى F3",
    key_save_failed = "لا يمكن حفظ زر فتح القائمة",
    capture_unavailable = "تعيين الزر غير متاح (vh.on_key مفقود)",
    lang_not_saved = "اللغة: %s — لكن غير محفوظة (%s)",
  },
  ru = {
    mod_sub = "Мод с дронами",
    drone_lost = "Дрон потерян: защита снижена",
    drone_removed_err = "Дрон убран: повторяющиеся ошибки",
    clearall_stopped_err = "Clear all остановлен: повторяющиеся ошибки",
    clearall_on = "Clear all ВКЛ: дроны преследуют цели в своей зоне (гражданские включительно)",
    clearall_off = "Clear all отключён",
    patrol_none = "Сканирование: сначала разверните хотя бы один дрон",
    patrol_noplayer = "Сканирование невозможно: игрок не найден",
    patrol_on = "Сканирование ВКЛ: круговое патрулирование (радиус %s м) — враги/вооружённые отмечены на миникарте",
    patrol_off = "Сканирование отключено: удержание на месте",
    protect_off = "Режим защиты отключён: удержание на месте",
    protect_none = "Режим защиты: сначала разверните хотя бы один дрон",
    protect_all_on = "ПОЛНАЯ защита: дроны следуют за вами и атакуют любого НПС",
    protect_on = "Режим защиты: дроны следуют за вами (враги и вооружённые)",
    zone_off = "Атака по метке отключена — возврат к исходным позициям",
    zone_none = "Атака по метке: сначала разверните хотя бы один дрон",
    zone_nowaypoint = "Метка не найдена — поставьте метку на карте, затем повторите",
    zone_on = "Атака по метке ВКЛ: %s м вокруг метки",
    not_now = "Сейчас нельзя: %s",
    max_drones = "Максимум %s дронов — D-pad вниз + B для отзыва",
    no_player = "Игрок не найден",
    model_missing = "Модель «%s» не найдена",
    spawn_refused = "Игра отклонила модель %s",
    no_gun_model = "Модель оружия не найдена: скриптовые выстрелы без видимого оружия",
    deployed = "Дрон развёрнут (%s/%s) — защита в радиусе %s м",
    deploy_err = "Развёртывание прервано (внутренняя ошибка): %s",
    no_active = "Нет активного дрона",
    all_recalled = "Все дроны отозваны",
    recalled_one = "Дрон отозван",
    remaining = "Дрон отозван — осталось %s",
    recalled_n = "Отозвано дронов: %s",
    drones_en_place = "Дронов на позиции: %s",
    status_firing = "Дроны: огонь по вражеской цели (%s)",
    status_inplace = "Дронов на позиции: %s/%s",
    tag_scan = "СКАНИРОВАНИЕ",
    tag_clear = "CLEAR ALL",
    tag_prot_all = "ПОЛНАЯ ЗАЩИТА",
    tag_prot = "ЗАЩИТА",
    tag_zone = "МЕТКА",
    st_firing_menu = "вражеская цель уничтожается",
    st_firing_page = "вражеская цель поражена",
    st_noclose = "нет цели в радиусе %s м",
    st_scan_short = "сканирование",
    st_scan_long = "сканирование активно",
    st_clear_short = "clear all",
    st_clear_long = "clear all активен",
    st_prot_all = "полная защита",
    st_prot = "защита",
    st_zone = "атака по метке",
    menu_deploy = "Развернуть дрон",
    menu_recall = "Отозвать дрон",
    menu_recall_all = "Отозвать все дроны",
    menu_scan = "Сканирование",
    menu_clearall = "Clear all (гражданские включительно)",
    menu_protect_def = "Защита: враги и вооружённые",
    menu_protect_all = "Защита: все",
    menu_waypoint = "Атака по метке",
    menu_key = "Клавиша открытия меню",
    menu_status = "Статус",
    menu_language = "Язык мода",
    page_scan = "Сканирование: вкл / выкл",
    page_clearall = "Clear all: вкл / выкл (гражданские включительно)",
    page_prot_def = "Защита: следить (враги и вооружённые)",
    page_prot_all = "Защита: следить (все)",
    page_zone = "Атака по метке: метка на карте",
    page_key = "Изменить клавишу открытия меню",
    footer_nav = "Вверх/вниз: навигация",
    footer_validate = "A/Enter: подтвердить",
    footer_close_key = "%s или B: закрыть",
    capture_title = "Новая клавиша открытия",
    capture_hint = "Нажмите нужную клавишу",
    capture_current = "Текущая: %s",
    capture_cancel = "B или Назад: отмена",
    key_reserved = "Клавиша «%s» зарезервирована (F13, F14, F15)",
    key_unassignable = "Клавишу нельзя назначить (например, кнопка геймпада)",
    key_set = "Клавиша открытия меню: %s",
    key_not_saved = "Клавиша «%s» активна, но не сохранена (%s)",
    key_unknown = "Клавиша «%s» не распознана — возврат к F3",
    key_save_failed = "Не удалось сохранить клавишу открытия меню",
    capture_unavailable = "Назначение клавиши недоступно (нет vh.on_key)",
    lang_not_saved = "Язык: %s — но не сохранён (%s)",
  },
}

-- Langue active ; « fr » par défaut. La variable a été déclarée en tête de
-- fichier (voir « Anticipation i18n ») pour les fonctions définies avant ce bloc.
lang = "fr"
do
  local okL, savedLang = pcall(vh.config.get, "menu", "lang", "fr")
  if okL and savedLang then
    savedLang = tostring(savedLang):lower()
    for _, code in ipairs(LANGUAGES) do
      if savedLang == code then lang = code break end
    end
  end
end

-- Traduit une clé ; les arguments passent par string.format (%s). Repli :
-- français puis la clé elle-même ; un format incompatible ne casse pas le mod.
-- La fonction de traduction a été déclarée en tête de fichier (voir
-- « Anticipation i18n ») pour les fonctions définies avant ce bloc.
t = function(key, ...)
  local s = (TXT[lang] and TXT[lang][key]) or TXT.fr[key] or key
  if select("#", ...) > 0 then
    local ok, out = pcall(string.format, s, ...)
    if ok then return out end
  end
  return s
end

local MENU_ITEMS = {
  { lkey = "menu_deploy",
    act = function() deploy() end },
  { lkey = "menu_recall",
    act = function()
      local n = removeLastDrone()
      if n == 0 then
        vh.notify(t("no_active"))
      elseif #drones == 0 then
        vh.notify(t("all_recalled"))
      else
        vh.notify(t("remaining", #drones))
      end
    end },
  { lkey = "menu_recall_all",
    act = function()
      local n = removeAllDrones()
      vh.notify(n > 0 and t("recalled_n", n) or t("no_active"))
    end },
  { lkey = "menu_scan",
    toggle = function() return patrolOn end,
    act = function() setPatrol(not patrolOn) end },
  { lkey = "menu_clearall",
    toggle = function() return clearAllOn end,
    act = function() setClearAll(not clearAllOn) end },
  { lkey = "menu_protect_def",
    toggle = function() return protectOn and protectLevel == "def" end,
    act = function() toggleProtect("def") end },
  { lkey = "menu_protect_all",
    toggle = function() return protectOn and protectLevel == "all" end,
    act = function() toggleProtect("all") end },
  { lkey = "menu_waypoint",
    toggle = function() return zoneActive end,
    act = function() toggleZone() end },
  { lkey = "menu_language",
    value = function() return LANG_NAMES[lang] or lang end,
    act = function()
      -- Cycle : la langue suivante de la liste, puis retour à la première.
      local i = 1
      for idx, code in ipairs(LANGUAGES) do
        if code == lang then i = idx break end
      end
      lang = LANGUAGES[i % #LANGUAGES + 1]
      local okL, savedL, whyL = pcall(vh.config.set, "menu", "lang", lang)
      if okL and not savedL then
        vh.notify(t("lang_not_saved", lang, tostring(whyL)))
      end
    end },
  { lkey = "menu_key",
    value = function() return menuKey end,
    act = function()
      capturing = true
      capturedName = nil
      captureWaitRelease = true
    end },
  { lkey = "menu_status",
    act = function()
      if #drones == 0 then
        vh.notify(t("no_active"))
      else
        local firing = false
        for _, d in ipairs(drones) do
          if d.target and alive(d.target) then firing = true break end
        end
        vh.notify(t("drones_en_place", #drones)
          .. (firing and (" — " .. t("st_firing_menu"))
                     or (" — " .. t("st_noclose", math.floor(RANGE))))
          .. (patrolOn and (" — " .. t("st_scan_short")) or "")
          .. (clearAllOn and (" — " .. t("st_clear_short")) or "")
          .. (protectOn and (protectLevel == "all" and (" — " .. t("st_prot_all"))
                                           or (" — " .. t("st_prot"))) or "")
          .. (zoneActive and (" — " .. t("st_zone")) or ""))
      end
    end },
}

local function drawMenu()
  local w = 0.42
  local rowH = 0.040
  local headH = 0.104            -- en-tête assez haut pour que la barre de
                                 -- séparation ne touche pas « Mod drone »
  local footH = 0.034
  local h = headH + rowH * #MENU_ITEMS + footH
  local x, y = 0.5 - w / 2, 0.5 - h / 2
  vh.draw.rect(x, y, w, h, 0x14181FE8)
  -- Titre « Leseize » (grosse police), « Mod drone » (plus petit) en dessous.
  vh.draw.text("Leseize", 0.5, y + 0.014, 0.046, 0xFFFFFFFF, 1)
  vh.draw.text(t("mod_sub"), 0.5, y + 0.060, 0.024, 0xFFB8C2CC, 1)
  vh.draw.rect(x + 0.02, y + headH - 0.010, w - 0.04, 0.0022, 0x66FFFFFF)
  for i, it in ipairs(MENU_ITEMS) do
    local ry = y + headH + (i - 1) * rowH
    local sel = (i == menuSel)
    if sel then
      vh.draw.rect(x + 0.012, ry + 0.002, w - 0.024, rowH - 0.006, 0x33A1FCFF)
    end
    local col = sel and 0xFFFFFFFF or 0xFFD2D6DC
    -- Libellé recalculé à chaque affichage : le changement de langue prend
    -- effet immédiatement (les libellés ne sont pas figés au chargement).
    local label = it.lkey and t(it.lkey) or it.label
    if it.toggle then
      if it.toggle() then
        label = label .. "  :  ON"
        col = 0xFF6BFF6B
      else
        label = label .. "  :  OFF"
      end
    elseif it.value then
      label = label .. "  :  " .. tostring(it.value())
      col = 0xFFA1FCFF
    end
    vh.draw.text(label, x + 0.030, ry + 0.008, 0.025, col, 0)
  end
  vh.draw.text(t("footer_nav") .. " · " .. t("footer_validate") .. " · "
    .. t("footer_close_key", menuKey),
    0.5, y + h - footH + 0.010, 0.017, 0xFF9AA4AE, 1)
end

-- --- Affichage ------------------------------------------------------------------------

local function drawStatus()
  local firing = false
  for _, d in ipairs(drones) do
    if d.target and alive(d.target) then firing = true break end
  end
  local line, col
  if firing then
    line = t("status_firing", #drones)
    col = 0xFF4040FF
  else
    line = t("status_inplace", #drones, MAX_DRONES)
    col = 0x66FF66FF
  end
  if patrolOn then
    line = line .. "  ·  " .. t("tag_scan")
  end
  if clearAllOn then
    line = line .. "  ·  " .. t("tag_clear")
  end
  if protectOn then
    line = line .. (protectLevel == "all" and ("  ·  " .. t("tag_prot_all"))
                                  or ("  ·  " .. t("tag_prot")))
  end
  if zoneActive then
    line = line .. "  ·  " .. t("tag_zone")
  end
  -- Barre d'information en haut à gauche.
  vh.draw.rect(0.012, 0.015, 0.38, 0.035, 0x101418E0)
  vh.draw.text(line, 0.02, 0.023, 0.020, col, 0)
end

-- --- Touche d'ouverture du menu : configurable -----------------------------------------
-- La touche par défaut est F3 ; le joueur peut la changer depuis le menu
-- (« Touche d'ouverture du menu »). Le choix est mémorisé dans config.ini
-- du mod ([menu], clé open — vh.config, depuis ViceHook 0.32.0) : il survit
-- aux redémarrages du jeu et aux mises à jour du mod, et le joueur peut
-- aussi éditer ce fichier à la main.

-- F13/F14/F15 servent déjà aux raccourcis de ce mod : un enregistrement de
-- touche identique les remplacerait (doc ViceHook) — ces touches sont donc
-- réservées et refusées à l'attribution.
local function isReservedKey(name)
  return name == "F13" or name == "F14" or name == "F15"
end

-- Ouvre/ferme le menu. Pendant l'attribution d'une touche, c'est on_key qui
-- lit la touche pressée : le hotkey reste inerte.
local function menuToggle()
  if capturing then return end
  menuOpen = not menuOpen
  if menuOpen then menuSel = 1 end
end

-- Enregistre `name` comme touche d'ouverture ; renvoie true si succès. Un
-- nom inconnu est une erreur (doc ViceHook) : d'où le pcall. L'ancienne
-- touche est ensuite retirée (vh.hotkey avec nil la désenregistre — doc).
local function registerMenuKey(name)
  local ok = pcall(vh.hotkey, name, menuToggle)
  if not ok then return false end
  if currentKey and currentKey ~= name then
    pcall(vh.hotkey, currentKey, nil)
  end
  currentKey = name
  return true
end

-- Applique la touche captée pendant l'attribution.
local function applyCapturedKey()
  local name = capturedName
  capturedName = nil
  capturing = false
  if isReservedKey(name) then
    vh.notify(t("key_reserved", tostring(name)))
    return
  end
  if not registerMenuKey(name) then
    vh.notify(t("key_unassignable"))
    return
  end
  menuKey = name
  local okCall, saved, why = pcall(vh.config.set, "menu", "open", name)
  if okCall and saved then
    vh.notify(t("key_set", name))
  else
    vh.notify(t("key_not_saved", tostring(name), tostring(why)))
  end
end

-- Écran d'attribution : la première touche enfoncée est capturée par on_key.
local function drawKeyCapture()
  local w, h = 0.46, 0.150
  local x, y = 0.5 - w / 2, 0.5 - h / 2
  vh.draw.rect(x, y, w, h, 0x14181FE8)
  vh.draw.text(t("capture_title"), 0.5, y + 0.014, 0.030, 0xFFFFFFFF, 1)
  vh.draw.text(t("capture_hint"), 0.5, y + 0.054, 0.022, 0xFFD2D6DC, 1)
  vh.draw.text(t("capture_current", tostring(menuKey)), 0.5, y + 0.086, 0.020, 0xFF6BFF6B, 1)
  vh.draw.text(t("capture_cancel"), 0.5, y + 0.116, 0.018, 0xFF9AA4AE, 1)
end

-- --- Entrées : menu « Leseize » -------------------------------------------------------
-- La touche d'ouverture (F3 par défaut, configurable) ouvre/ferme le menu.
-- Navigation :
-- D-pad manette (avec anti-répétition) ou flèches clavier
-- (vh.key_pressed). La manette est bloquée tant que le menu est ouvert pour
-- que le jeu ne reçoive pas les touches de navigation.

vh.on_frame(function()
  local pad = vh.pad()

  if capturing then
    -- Attribution de la touche d'ouverture : la première touche enfoncée
    -- (capture via on_key) est appliquée ; B annule. Le clavier est bloqué
    -- pour que le jeu ne reçoive pas les touches d'essai.
    if vh.block_pad then
      vh.block_pad("up", "down", "a", "b")
    end
    if vh.block_input then
      vh.block_input("keyboard")
    end
    if pad and pad.b and not wasB then
      capturing = false
    elseif capturedName then
      applyCapturedKey()
    end
    drawKeyCapture()
  elseif menuOpen then
    if vh.block_pad then
      vh.block_pad("up", "down", "a", "b")
    end
    if vh.key_pressed("UP") or (pad and pad.up and not wasUp) then
      menuSel = menuSel - 1
    elseif vh.key_pressed("DOWN") or (pad and pad.down and not wasDown) then
      menuSel = menuSel + 1
    end
    if menuSel < 1 then menuSel = #MENU_ITEMS end
    if menuSel > #MENU_ITEMS then menuSel = 1 end
    -- Validation : A (manette) ou Entrée/Espace (clavier).
    if (pad and pad.a and not wasA)
      or vh.key_pressed("ENTER") or vh.key_pressed("SPACE") then
      local it = MENU_ITEMS[menuSel]
      if it then it.act() end
    end
    -- Fermeture : B (manette) ou Retour (clavier).
    if (pad and pad.b and not wasB) or vh.key_pressed("BACK") then
      menuOpen = false
    end
    drawMenu()
  end

  wasA = (pad and pad.a) or false
  wasB = (pad and pad.b) or false
  wasUp = (pad and pad.up) or false
  wasDown = (pad and pad.down) or false

  if #drones > 0 then drawStatus() end
end)

-- --- Page de menu (secours sans manette) et raccourcis ----------------------------------

-- La page de menu dépend de ViceMenu. Sans lui (ou si l'API page manque),
-- vh.page peut échouer : le mod se replie alors sur le sélecteur D-pad et les
-- raccourcis clavier.
local okPage, page = pcall(vh.page, "Drone surplace")

if okPage and page then
  page:action(t("menu_deploy"), function() deploy() end)

  page:action(t("menu_recall"), function()
    local n = removeLastDrone()
    vh.notify(n > 0 and t("recalled_one") or t("no_active"))
  end)

  page:action(t("menu_recall_all"), function()
    local n = removeAllDrones()
    vh.notify(n > 0 and t("recalled_n", n) or t("no_active"))
  end)

  page:action(t("page_scan"), function()
    setPatrol(not patrolOn)
  end)

  page:action(t("page_clearall"), function()
    setClearAll(not clearAllOn)
  end)

  page:action(t("page_prot_def"), function()
    toggleProtect("def")
  end)

  page:action(t("page_prot_all"), function()
    toggleProtect("all")
  end)

  page:action(t("page_zone"), function()
    toggleZone()
  end)

  page:action(t("page_key"), function()
    capturing = true
    capturedName = nil
    captureWaitRelease = true
  end)

  page:action(t("menu_status"), function()
    if #drones == 0 then
      vh.notify(t("no_active"))
    else
      local firing = false
      for _, d in ipairs(drones) do
        if d.target and alive(d.target) then firing = true break end
      end
      vh.notify(t("drones_en_place", #drones)
        .. (firing and (" — " .. t("st_firing_page"))
                   or (" — " .. t("st_noclose", math.floor(RANGE))))
        .. (patrolOn and (" — " .. t("st_scan_long")) or "")
        .. (clearAllOn and (" — " .. t("st_clear_long")) or ""))
    end
  end)
end

-- Raccourcis clavier : F13 déployer/rappeler tous, F14 balayage, F15 clear
-- all. (D'après la doc ViceHook, F13 à F24 sont libres ; F9/F10 sont utilisés
-- par larp/VODKA — évités.)
vh.hotkey("F13", function()
  if #drones == 0 then
    deploy()
  else
    local n = removeAllDrones()
    vh.notify(t("recalled_n", n))
  end
end)
vh.hotkey("F14", function() setPatrol(not patrolOn) end)
vh.hotkey("F15", function() setClearAll(not clearAllOn) end)

-- Touche d'ouverture du menu : F3 par défaut, ou le choix mémorisé dans
-- config.ini ([menu], clé open). (La doc ViceHook liste F1-F3 parmi les
-- touches de VIctory ; les deux réagiront, ce qui est sans impact pour ce
-- mod.) Un nom non reconnu fait retour à F3.
local okCfg, savedKey = pcall(vh.config.get, "menu", "open", "F3")
if not (okCfg and type(savedKey) == "string") then savedKey = "F3" end
savedKey = savedKey:upper()
if savedKey == "" or isReservedKey(savedKey) then savedKey = "F3" end
if registerMenuKey(savedKey) then
  menuKey = savedKey
elseif savedKey ~= "F3" and registerMenuKey("F3") then
  menuKey = "F3"
  vh.notify(t("key_unknown", savedKey))
else
  vh.notify(t("key_save_failed"))
end

-- Capture des touches pour l'attribution (voir applyCapturedKey) : on_key
-- donne le nom de chaque touche enfoncée. Les touches spéciales (Shift,
-- Ctrl, Alt, souris) arrivent par leur code VK numérique → forme « 0x10 ».
local okOnKey = pcall(vh.on_key, function(key, down)
  if not capturing then return end
  if captureWaitRelease then
    -- La touche de validation peut arriver après le début de l'attribution
    -- (ordre interne de ViceHook non garanti) : tout ignorer jusqu'à son
    -- relâchement.
    if not down then captureWaitRelease = false end
    return
  end
  if not down then return end
  local name = tostring(key)
  if tonumber(name) then
    name = string.format("0x%02X", tonumber(name))
  else
    name = name:upper()
  end
  if name == "BACK" then
    capturing = false            -- annulation de l'attribution
  else
    capturedName = name
  end
end)
if not okOnKey then
  vh.notify(t("capture_unavailable"))
end

-- --- Nettoyage à la fermeture / recharge du mod --------------------------------------------

vh.on_unload(function()
  setClearAll(false)
  protectOn = false
  protectLevel = nil
  menuOpen = false
  capturing = false
  capturedName = nil
  zoneActive = false
  zonePos = nil
  removeAllDrones()
  -- Les drones survivent au rechargement du mod : supprimer aussi les éventuels
  -- restes tagués (au cas où la référence locale aurait été perdue).
  for _, e in ipairs(vh.entities_owned(OWNER_TAG) or {}) do
    vh.delete_entity(e)
  end
end)