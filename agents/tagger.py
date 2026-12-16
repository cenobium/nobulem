#!/usr/bin/env python3
"""Heuristic semantic tagger for the 1,044 recovered proto builders of stage 3.

Reads:
  agents/cleaner_index.tsv      (key, category, orig_bytes, candidate_line, hints)
  agents/clean_candidate.lua    (cleaned, pretty-printed stage 3)
  agents/strings.txt            (decoded string literals per owner)
Writes:
  agents/proto_catalog.tsv
  agents/proto_catalog.md
  agents/proto_semantic_names.tsv

Read-only static analysis: no Lua code is executed.
"""
from __future__ import annotations

import csv
import re
import sys
from collections import Counter, defaultdict
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
AG = ROOT / "agents"

# ---------------------------------------------------------------------------
# Manual semantic names for the largest / clearest protos (evidence-checked by
# reading hints, string literals and calls in agents/clean_candidate.lua).
# key: (category, suggested_name, confidence, evidence)
# ---------------------------------------------------------------------------
OVERRIDES = {
    6730: ("rocket", "rocket_controller_fire_hook", "high", "Knit RocketController; wraps Fire via nobulemWire; TorpedoControl/DepthCharge/GuidedBomb behaviors"),
    4669: ("esp", "collectible_esp_box_renderer", "high", "Collectibles/Crate Workspace, PromptPart/ProximityPrompt, box corners, healthText, name tags"),
    14285: ("economy", "tutorial_cash_run_buyer", "high", "TutorialCashRun, leaderstats/Rebirths, ItemPriority buy priority, price/GetCost/FireServer"),
    7851: ("aimbot", "target_crosshair_scorer", "high", "Crosshair tags, Distance/Low Health/Best Bone, target scoring and WorldToViewportPoint"),
    7916: ("targeting", "tkr_rampage_spectate_state", "medium", "TKRampage state: Off/No Target/Target Loading/Strafing, TKPlayerSpectate, ClearSelection"),
    7453: ("carry", "quest_travel_executor", "high", "cash/Travel/owner/quest; drives character to loadedTarget with BindToRenderStep and Touch"),
    3782: ("camera", "spectate_camera_controller", "high", "MinZoom/MaxZoom/MouseBehavior/CameraYaw/Pitch/Dist; NobulemTargetSpectate, TKSpectateDistance"),
    1257: ("combat", "vehicle_cannon_fire_controller", "high", "VL_Cannon/VL_InstantCharge, activeGuns, nextShot, scan loop, SetText weapon widget"),
    14424: ("vehicle", "vehicle_type_action_router", "high", "DestroyVehicle/DamageVehicle/OnVehicleType, mount/weapon/ItemType across vehicle classes"),
    8890: ("aimbot", "closest_player_target_finder", "high", "Closest/Players/HumanoidRootPart; target list sorted by camera distance"),
    12186: ("carry", "carry_and_deposit_state_machine", "high", "No carried item / Deposit / Waiting for an available deposit / PartCrate, status, diagnosticFailure"),
    14144: ("camera", "third_person_camera_controller", "high", "CameraGeneration/CameraDistance/CameraYaw/Pitch, UserInputType, UpperTorso/Torso"),
    657: ("silentaim", "silent_ballistics_solver", "high", "overrideAim/Vector3/SilentBallistics/AimOffset/SilentLead, SolveTurret/PointToWorldSpace"),
    6086: ("aimbot", "aimbot_mouse_controller", "high", "Aimbot, Center of Screen, mousemoverel, TargetPart, Visible"),
    11437: ("carry", "carry_action_tracker", "high", "Touch/ActionType/BasePart/owner/carryStart carry coordination and timestamps"),
    13378: ("automation", "duo_operation_auto_runner", "high", "DuoOperation, Pick an operation, Waiting for respawn, reasons/status"),
    2553: ("carry", "munition_carry_controller", "high", "MunitionBackpack/MunitionCarryHop, Waiting for munition data, factory, clock"),
    6552: ("duo", "duo_quest_partner_victim_helper", "high", "helper is on your team, role/quest/partner, victimSpot, Position/Health"),
    4633: ("combat", "toolservice_action_executor", "medium", "Knit ToolService ExecuteAction, Disconnect, Position"),
    16281: ("duo", "duo_quest_target_helper", "high", "role/quest/partner/targets, sub, Value/Position"),
    16156: ("automation", "auto_quest_runner", "high", "Quest Status: Queued/Waiting, AutoQuestEnabled, drone, parts"),
    9101: ("esp", "team_enemy_color_classifier", "high", "HumanoidRootPart/Humanoid/Teammates/Enemies/ColorMode, character flags"),
    613: ("rocket", "rocket_settings_swap_watcher", "high", "RocketSettings, SwappedOut, FindFirstChild/CFrame/GetAttribute"),
    13090: ("silentaim", "silent_aim_target_selector", "high", "Silent, Center of Screen, Value/Visible/Target"),
    6359: ("silentaim", "seeker_ray_direction_resolver", "high", "Seeker, Vector3, Direction/Origin/Magnitude"),
    2265: ("diagnostics", "cash_status_diagnostics", "medium", "Active/Idle/None diagnostics, cash, Magnitude/Position"),
    9177: ("utility", "opaque_helper_9177", "low", "no string literals/hints; mixed utility body"),
    4262: ("automation", "metro_station_runner", "high", "Metro, Pick a station first, CooldownRemaining, SetText"),
    3748: ("automation", "auto_spin_controller", "high", "SendNotification, Auto Spin, AutoSpinPlayer, Enums"),
    8226: ("automation", "auto_weapon_loadout", "high", "AutoWeaponLoadout, Loadout 1, Waiting for the loadout menu to close"),
    3603: ("rocket", "rocket_launcher_ready_monitor", "high", "launcher gone / not streamed in / rocket controller missing / reloading"),
    14881: ("serverhop", "server_hop_controller", "high", "Teleport failed, Looking for a new server, PlaceId, TeleportState"),
    6497: ("combat", "combat_hit_logger", "high", "Bullets/Rockets, ShotsFired, damage stats, floor"),
    3435: ("esp", "enemy_box_fill_renderer", "high", "EnemyBoxFillColor/Square/barBack/EnemyInfoColor/TracerOrigin"),
    6620: ("automation", "cosmic_fragment_collector", "high", "CosmicFragment, Daily research cap, fragment, pickupPrompt"),
    2327: ("esp", "vehicle_info_tag_renderer", "high", "%.0f studs | %s | %s, vehicle/no gun, Health"),
    16231: ("carry", "oil_barrel_carry_controller", "high", "PartCrate/OilBarrel/Pickup/carryOwner, diagnosticFailure"),
    10554: ("automation", "buy_pads_after_farm", "high", "CollectibleService, BuyPadsAfterFarm, tycoon, readySince"),
    9305: ("combat", "fire_gun_aim_wrapper", "medium", "FireGun, Instance/Vector3, Magnitude/FindFirstChild"),
    8962: ("inventory", "cosmetic_accessory_controller", "high", "Accessory/Hat/Shirt/Pants, GetChildren"),
    13334: ("automation", "auto_capture_controller", "high", "AutoCaptureEnabled, Capture Status: Queued, cancelled"),
    4819: ("automation", "auto_capture_point_checker", "high", "AutoCaptureEnabled, Checking point, points/cancelled"),
    1798: ("world", "crate_claim_owner_classifier", "high", "Disabled/Claimed/PartCrate/Owner, friends, UserId"),
    6527: ("esp", "hit_chams_renderer", "high", "HitChamsOnlyLast/HitChamsType/Neon/HitChamsFillColor/ghosts"),
    988: ("esp", "entity_visual_manager", "high", "typeKey/drawings/box3dLines/highlight/outline"),
    520: ("automation", "tycoon_repair_controller", "high", "Broken/Damaged, Waiting for tycoon, Nothing to repair"),
    7853: ("combat", "weapon_status_widget", "high", "Weapon: equip a gun / select a cannon, muzzle, origin"),
    10998: ("vehicle", "vehicle_obstacle_navigator", "high", "Vehicle/Tank/Hovercraft/Obstacle/waypoint"),
    1883: ("esp", "target_status_label", "high", "State:/Target:/Health: %d / %d, SetText"),
    5736: ("world", "tycoon_purchased_objects_scanner", "high", "PurchasedObjects, SmokePart, weapons, dirty"),
    11227: ("combat", "bullet_hit_fire_controller", "high", "BulletHit/Equip/FireServer, prepare/unpack"),
    12203: ("automation", "auto_armor_loadout", "high", "ArmorData, AutoArmorLoadout, Current Loadout"),
    2423: ("automation", "oil_hand_pump_controller", "high", "hand pump, Operator, Hand pumping oil, ManualPumpStroke"),
    4385: ("rocket", "vehicle_missile_lock_overrides", "high", "VL_MissileInstantLock/LockAny, VL_FastTraverse, vehicle/controller"),
    1386: ("ui", "circle_ui_element_factory", "high", "Frame/Circle/UICorner/UIStroke/fromOffset"),
    5798: ("automation", "tutorial_cash_run_restart", "high", "TutorialService/BuggyCashRun/Restarting tutorial cash run"),
    6766: ("combat", "fire_module_client_thread", "high", "thread/dead/FireModuleClient, clock"),
    6407: ("esp", "beam_tracer_renderer", "high", "Line/Beam/Color/outline/Gradient"),
    12853: ("movement", "bhop_movement_controller", "high", "bhop/minecraft/CFrame/Velocity/GetState"),
    14185: ("world", "cash_pad_touch_collector", "high", "BasePart/cash/Touch/PadRetryInterval/valid"),
    2932: ("duo", "duo_quest_partner_combat_helper", "high", "helper is on your team, role/quest/partner, victimSpot"),
    12837: ("camera", "third_person_strafe_camera", "high", "NobulemStrafeThirdPerson, MouseBehavior, CameraMode/Generation"),
    11182: ("automation", "base_cram_turret_automation", "medium", "Waiting for respawn/Claim a base/C-RAM/Turret remotes"),
    13986: ("vehicle", "submarine_controller", "high", "Submarine, controls, open water, submarine bay, targets"),
    137: ("world", "unpurchased_buttons_monitor", "medium", "UnpurchasedButtons/PurchasedObjects/Essentials/Oil Collector"),
    15415: ("movement", "target_stream_mode_controller", "medium", "TKStreamMode/Smart/TKStreamParallel/Timeout/StreamHold"),
    10206: ("combat", "rocket_weapon_reload_monitor", "high", "No rocket weapon available, Reloading, launcher, Launcher busy"),
    14975: ("inventory", "auto_equip_on_death", "high", "Local Dead, TKAutoEquip, Backpack, Tool, ReequipAt"),
    15159: ("combat", "damage_stats_hud", "high", "Damage Dealt/Damage Taken/Last 10s, format, SetText"),
    202: ("world", "cash_interaction_prompt", "medium", "cash/Interaction/prompt/clock"),
    8044: ("vehicle", "uav_remote_controller", "high", "Humanoid/Model/Destroyed/remoteUAV"),
    1894: ("vehicle", "seat_guard_controller", "high", "humanoid/enabled/SeatWeld/ProximityPrompt/Seated"),
    826: ("automation", "nuke_auto_escape", "high", "NUKE [%d studs from impact]/Nuke/Escaped the blast radius/NukeAutoEscape"),
    10064: ("world", "purchased_object_prompt_tracker", "high", "PurchasedObjects/ProximityPrompt/BasePart/Attachment/ObjectText"),
    12070: ("economy", "tycoon_shield_scanner", "high", "Tycoon/Tycoons/Essentials/Shield/Dome"),
    13317: ("combat", "vehicle_turret_controller", "high", "vehicle/turretGui/controller/module/aim/fire"),
    13279: ("world", "collectible_type_filter", "high", "Disabled/IsUsed/CollectibleTypes/IsDescendantOf"),
    10532: ("combat", "turret_system_gunfire_controller", "high", "TurretSystem/Gunfire/Token/vehicle/Target/ExpiresAt"),
    4597: ("world", "tycoon_munition_exclude_filter", "high", "Tycoon/Tycoons/MunitionExcludePlayers/Owner/friends"),
    1960: ("rocket", "missile_instant_lock_controller", "high", "VL_MissileInstantLock/VL_MissileLockAny/LockOnTime/lockStock"),
    10513: ("esp", "enemy_skeleton_renderer", "high", "bone/EnemySkeletonColor/head/Circle/WorldToViewportPoint"),
    1757: ("esp", "ragebot_status_text", "high", "ragebot locked/searching, TextTransparency/Tween/Create"),
    9565: ("automation", "airstrike_nuke_cooldown_status", "high", "Airstrike: Cooldown/Munitions, Nuke: Cooldown/Ready"),
    15970: ("combat", "acs_engine_config_loader", "high", "ACS_Engine/ServerConfigs/Config/DamageMult/AntiDrown"),
    12358: ("movement", "key_input_cframe_mover", "medium", "IsKeyDown/KeyCode/CFrame"),
    10027: ("aimbot", "target_distance_ballistics_calc", "medium", "HumanoidRootPart/Magnitude/BSpeed/Distance"),
    9886: ("combat", "artillery_arc_solver", "high", "Vector3/ArcRange/HighArc/Magnitude"),
    6843: ("automation", "research_status_monitor", "high", "Research Status/Next Action/Buy the Lab Terminal"),
    5265: ("combat", "artillery_aim_controller", "high", "overrideAim/vehicle/ArtilleryAimPart/ArtilleryEnabled"),
    11545: ("automation", "nuke_launch_automation", "high", "Nuke: Pick a base/Claim a base/NukeLaunchBase"),
    4550: ("aimbot", "triggerbot_target_finder", "high", "Model/Humanoid/Head/TriggerbotHitParts/TriggerbotIgnore"),
    14020: ("player", "live_player_tracker", "medium", "Pos/Name/Live/Wide/DiedAt"),
    5811: ("automation", "vehicle_airdrop_automation", "high", "Airdrop: Pick a vehicle/Cooldown/Need munitions/Airstrike Target"),
    1935: ("player", "humanoid_vehicle_state_helper", "medium", "Humanoid/vehicle/PlayerGui/IsDescendantOf"),
    12950: ("duo", "duo_partner_status_monitor", "high", "Partner: online/offline/Health"),
    14935: ("inventory", "tool_animations_resync", "medium", "Tool/Settings/Animations/ModuleScript/resync"),
    4083: ("combat", "gunfire_fire_gun_weak_table", "high", "__mode/gunCaster/FireGun/NobulemGunfireFireGun"),
    14882: ("automation", "airstrike_selector", "high", "Airstrike: Pick a type/cooldown/Need munitions"),
    13684: ("camera", "target_spectate_controller", "high", "NobulemTargetSpectate/Humanoid/CameraGen/Disconnect/CameraBound"),
    13743: ("diagnostics", "damage_breakdown_logger", "high", "Unknown/likely/env/vehicle/explosive/BestTaken"),
    594: ("ui", "shape_geometry_renderer", "medium", "Vector2/Circle/Square/Hexagon, Position/Radius/Rotation"),
    9241: ("world", "clickable_prompt_watcher", "medium", "BasePart/CFrame/Parent/ClickablePrompt"),
    12721: ("ui", "touch_button_fire_controller", "medium", "GuiObject/InputState/GuiButton/touchConnections/touchFire"),
    16295: ("quest", "collect_operation_state", "high", "Collection/CollectOperation/Quest Status: Collecting/waitFor/AssemblyLinearVelocity"),
    341: ("automation", "tutorial_controller_hook", "high", "Knit TutorialController, Enums, Canceled"),
    12488: ("world", "model_prompt_position_helper", "medium", "model/prompt/position/type/Magnitude"),
    11988: ("combat", "ballistics_speed_damage_calc", "medium", "Magnitude/BSpeed/Damage"),
    15263: ("movement", "strafe_state_helper", "medium", "HumanoidRootPart/Humanoid/Strafe/Visible/CFrame"),
    4784: ("quest", "task_modifier_table", "medium", "Type/Modifiers/Requirement/Contents/Tasks/entries"),
    15885: ("automation", "auto_repair_runner", "high", "repair/Walking to/Repair/owner/AssemblyLinearVelocity"),
    2559: ("automation", "auto_free_camo_spins", "high", "CamoGifts/Free Camo Spins/SkinService/CamoCaseSpin/AutoFreeCamoSpins"),
    7618: ("world", "point_capture_controller", "high", "points/held/ours/pos/Position/source"),
    3092: ("ui", "graphics_quality_controller", "high", "graphics/GlobalShadows/QualityLevel/Graphics quality controls unavailable"),
    11798: ("movement", "key_axis_input_helper", "medium", "IsKeyDown/KeyCode/yAxis"),
    16300: ("inventory", "grenade_backpack_fetcher", "high", "PurchasedObjects/Attachment/BasePart/grenadeFetched/Backpack"),
    13676: ("silentaim", "silent_magic_target_hook", "high", "SilentMagicAimedOnly/Vector3/Instance/Model"),
    11091: ("automation", "rpg_repair_controller", "high", "Needs an RPG Giver in this base/Health/repair/GetPivot"),
    12571: ("combat", "weapon_charge_reload_tracker", "high", "Reloading/ChargesLeft/BodyAttach/BasePart"),
    8939: ("aimbot", "raycast_fire_target_lock", "medium", "Raycast/FireServer/Active/Enabled/IsTargeting"),
    6522: ("combat", "artillery_aim_override", "high", "overrideAim/ArtilleryAimPart/ArtilleryEnabled/BulletDrop"),
    1824: ("automation", "auto_claim_quest_rewards", "high", "BrandService/Quests: Data unavailable/ClaimReward/AutoClaimQuestReward"),
    144: ("vehicle", "plane_ejection_seat_controller", "high", "plane/ejection seat/Waiting for %s Parts/Spawn"),
    12301: ("automation", "auto_give_up_notifier", "high", "Title/Auto Give Up/Description/Time/spawn"),
    1996: ("economy", "tycoon_upgrade_catalog", "medium", "name/upgrade/display/controller/Stages/DisplayName"),
    13784: ("utility", "cframe_position_helper", "low", "Position/Parent/CFrame"),
    4303: ("combat", "weapon_fire_mode_controller", "high", "Mode/RPG/Javelin/Explosive/FireModes"),
    6242: ("utility", "connection_registry_helper", "medium", "Parent/connect/insert"),
    2047: ("economy", "upgrade_rank_rewards", "medium", "rank/reward/FindFirstChild/dependencies/names"),
    7996: ("world", "collectible_claim_state", "medium", "Claimed/LastClaimedPlayer/carryEvidence/clock"),
    1013: ("world", "crate_workspace_classifier", "high", "PartCrate/Collectibles Workspace/Crate Workspace/Model/typeKey classification"),
    10629: ("utility", "knit_package_unpack", "high", "WaitForChild(Packages)/Knit; returns unpacked module table"),
    946: ("utility", "registered_object_remover", "medium", "objects registry, pcall Remove, clears slot"),
    3466: ("ragebot", "ragebot_fov_renderer", "high", "RagebotDrawFOV/RagebotFOVColor/RagebotLimitFOV; updates FOV circle visibility"),
    13977: ("combat", "active_gun_settings_lookup", "medium", "currentGun/activeGuns/allSettings lookup across vehicles"),
    358: ("vehicle", "game_systems_workspace_scanner", "medium", "Game Systems: APC/Tank/Hovercraft/Drone/Vehicle workspace scanning"),
    3102: ("player", "staff_list_label", "high", "Staff in server: none / Staff in server: list, SetText"),
    53: ("combat", "tool_ballistics_lookup", "medium", "Tool, BDrop, BSpeed, FindFirstChildOfClass"),
    2704: ("player", "void_when_idle_state", "medium", "TKVoidWhenIdle / Voided state"),
    736: ("ui", "spectate_target_list_label", "medium", "[Targets] label, NobulemTargetSpectate, LastInfoAt/LastStatusAt/Unloaded"),
    611: ("utility", "executor_fps_cap", "high", "FPS cap unsupported/Executor rejected FPS cap/fpsChanged"),
    11514: ("utility", "opaque_helper_11514", "low", "no string literals/hints; 1582 B helper"),
    11106: ("utility", "module_operations_loader", "medium", "Modules/Tables/Operations ModuleScript loader"),
    15579: ("economy", "oil_and_gas_controller", "medium", "oil/Oil & Gas/gas/drill, lower"),
    10374: ("combat", "turret_controller_custom_guns", "high", "TurretSystem/TurretController/CustomGuns/SharedUtil/GetRocketModel"),
    13963: ("inventory", "gun_skin_animation_controller", "high", "animatedGunSkins/SK_Enable/SettingsFolder, applyFolder"),
    5292: ("esp", "hitmarker_controller", "high", "HitMarkerEnabled/HitMarkerColor/kill/markerId"),
    3056: ("targeting", "submarine_spot_finder", "medium", "sub/spot/target/subSpots, GetPivot/Position"),
    231: ("aimbot", "target_list_manager", "medium", "TargetList, lockAdded, targetListAdded, remove"),
    16359: ("automation", "vehicle_part_requirement_check", "medium", "does not own a / owns no / not enough Parts for a resource"),
    11525: ("esp", "nobulem_hit_effect", "high", "NobulemHit/HitEffectColor/ParticleEmitter/Attachment"),
    2935: ("esp", "world_lighting_controller", "medium", "WorldEnabled/Ambient/Value"),
    6011: ("utility", "table_clone_history", "medium", "table/clone/original/history"),
    13372: ("utility", "table_restore_history", "medium", "table/original/fields/history"),
    109: ("utility", "hex_color_parser", "high", "Color3, ^%x+$, fromRGB, match"),
    13033: ("vehicle", "player_mount_controller", "high", "MountController/AllPlayerMounts/CurrentlyControlling/CurrentlyRiding"),
    15514: ("inventory", "animated_skin_vfx_controller", "high", "SK_Enable/SK_Animated/CustomVFX/VFXUsing/slots"),
    6569: ("quest", "progress_parts_tracker", "medium", "Progress/parts/Completed"),
    8548: ("movement", "velocity_motion_helper", "medium", "velocity/Magnitude/Motion"),
    4451: ("player", "faction_data_lookup", "medium", "FactionSysRS/FactionData/BasicFactionData/FactionTag"),
    7244: ("movement", "void_type_selector", "medium", "TKVoidType/Random/Bait/Vertical"),
    15422: ("esp", "neon_glow_renderer", "medium", "Glow/Transparency/Color/Material"),
    13901: ("economy", "tycoon_dome_finder", "medium", "Dome/Magnitude/Parent/Position"),
    6396: ("inventory", "riot_shield_detector", "medium", "Riot Shield/SRiot Shield/riot shield"),
    11075: ("combat", "mouse_fire_input_controller", "high", "mouse1release/VirtualInputManager/Holding/GetMouseLocation"),
    7232: ("combat", "victim_spot_angle_check", "medium", "victimSpot/LookVector/Magnitude"),
    10512: ("combat", "ballistic_speed_distance_lookup", "medium", "BSpeed/Magnitude"),
    3869: ("combat", "magnitude_only_helper", "low", "Magnitude-only calculation"),
    9700: ("utility", "folder_instance_helper", "medium", "Instance/Folder/Parent"),
    36: ("ui", "progress_bar_glyph_builder", "medium", "no direct strings; runtime B[I(lit,num)] lookup in 20-step progress bar"),
    25: ("combat", "pellet_spread_tracker", "medium", "loop over pellets with upvalue callbacks"),
    4625: ("economy", "tycoon_stage_display", "medium", "Stages/DisplayName/Upgrade display lookup"),
    7138: ("player", "health_value_helper", "medium", "Health/MaxHealth/ValueBase/GetAttribute"),
    7564: ("world", "prompt_distance_calculator", "medium", "PurchasedObjects/ProximityPrompt/sqrt distance"),
    7740: ("utility", "cframe_position_helper", "medium", "CFrame/Position helper"),
    7637: ("utility", "pending_task_helper", "medium", "pending callback guard"),
    6862: ("automation", "afk_detection_guard", "medium", "AFKDetection/LocalScript/Enabled watch"),
    3888: ("vehicle", "game_systems_vehicle_check", "medium", "Game Systems/BasePart/AssemblyRootPart/IsDescendantOf"),
    14274: ("automation", "spawn_claim_waiter", "medium", "Claim/Spawn/wait loop"),
    12384: ("player", "character_head_lookup", "medium", "Humanoid/Head/HumanoidRootPart/Character lookup"),
    9850: ("automation", "weapon_stealer_status", "high", "WeaponStealerSkipOwnTycoon/Status/Taking/Timed/SetText"),
    113: ("inventory", "skin_link_controller", "medium", "SK_Primary/SK_Link/SK_Secondary skin fields"),
    75: ("world", "capture_point_limb_register", "medium", "CapturePoint/Register/Limb/Name/WaitForChild"),
    51: ("vehicle", "submarine_value_accessor", "medium", "Submarine/Value accessor"),
    1585: ("utility", "hold_duration_helper", "medium", "HoldDuration helper"),
    7787: ("world", "water_part_detector", "medium", "Water/BasePart/Model/Humanoid/Material/CanCollide"),
    4815: ("utility", "active_state_helper", "low", "active flag helper"),
    9352: ("utility", "value_accessor", "low", "Value forwarding helper"),
    6794: ("silentaim", "jet_silent_fov_ammo_check", "high", "Ammo/PlaneCrosshair/BasePart/SilentFOVJetAim"),
}

# ---------------------------------------------------------------------------
# Keyword scoring rules. Each entry: (category, pattern, weight). Patterns
# are matched case-sensitively; occurrence counts are capped per pattern.
# ---------------------------------------------------------------------------
RULES = [
    # ragebot
    ("ragebot", r"Ragebot", 12), ("ragebot", r"RagebotLimitFOV", 8), ("ragebot", r"RagebotDrawFOV", 10),
    ("ragebot", r"RagebotFOVColor", 8), ("ragebot", r"RagebotHitPart", 8), ("ragebot", r"RagebotAutoEquip", 8),
    ("ragebot", r"RagebotVehicleTypes", 8), ("ragebot", r"RagebotOnScreenOnly", 8), ("ragebot", r"CastAimRay", 4),
    ("ragebot", r"RagebotHitbox", 8), ("ragebot", r"Ragebot[A-Za-z]+", 3), ("ragebot", r"TKRampage", 2),
    # aimbot / triggerbot
    ("aimbot", r"Aimbot", 14), ("aimbot", r"aimbot", 8), ("aimbot", r"Center of Screen", 6),
    ("aimbot", r"mousemoverel", 8), ("aimbot", r"Triggerbot[A-Za-z]+", 8), ("aimbot", r"TargetPart", 2),
    ("aimbot", r"overrideAim", 1), ("aimbot", r"AimOffset", 2), ("aimbot", r"AimPart", 2),
    ("aimbot", r"CameraDistance", 1), ("aimbot", r"WorldToViewportPoint", 1),
    # silent aim
    ("silentaim", r"SilentAim", 14), ("silentaim", r"SilentMagic", 10), ("silentaim", r"SilentBallistics", 10),
    ("silentaim", r"SilentFOV", 8), ("silentaim", r"SilentLead", 8), ("silentaim", r"Silent", 3),
    ("silentaim", r"Seeker", 6), ("silentaim", r"BulletDrop", 2), ("silentaim", r"turret magic", 4),
    # ESP / visuals
    ("esp", r"EnemyBoxColor", 12), ("esp", r"EnemyBoxFillColor", 12), ("esp", r"box3d", 10),
    ("esp", r"boxOutline", 8), ("esp", r"HitChams", 12), ("esp", r"Chams", 10), ("esp", r"Highlight", 4),
    ("esp", r"drawings", 6), ("esp", r"Tracer", 8), ("esp", r"healthText", 8), ("esp", r"EnemySkeleton", 10),
    ("esp", r"NameTag", 8), ("esp", r"Crosshair", 6), ("esp", r"NukeESP", 8), ("esp", r"ESP", 8),
    ("esp", r"ghosts", 4), ("esp", r"BillboardGui", 2), ("esp", r"ColorMode", 3), ("esp", r"barBack", 3),
    ("esp", r"outline", 2), ("esp", r"Outline", 2), ("esp", r"FOVColor", 2), ("esp", r"TextTransparency", 2),
    # combat
    ("combat", r"FireGun", 6), ("combat", r"FireServer", 3), ("combat", r"BulletHit", 6),
    ("combat", r"FireModuleClient", 6), ("combat", r"Gunfire", 5), ("combat", r"Reloading", 5),
    ("combat", r"Launcher busy", 6), ("combat", r"Artillery", 4), ("combat", r"Airstrike", 4),
    ("combat", r"Kill All", 8), ("combat", r"KillAll", 8), ("combat", r"Damage Dealt", 4),
    ("combat", r"Damage Taken", 4), ("combat", r"Shots Fired", 5), ("combat", r"FireRate", 3),
    ("combat", r"Ammo", 3), ("combat", r"Bullets", 3), ("combat", r"Rockets", 2), ("combat", r"RPM", 2),
    ("combat", r"weapon", 2), ("combat", r"Weapon", 2), ("combat", r"launcher", 3), ("combat", r"Missile", 2),
    ("combat", r"RPG", 3), ("combat", r"Javelin", 4), ("combat", r"Cannon", 3), ("combat", r"magazine", 2),
    ("combat", r"FireModes", 4), ("combat", r"Bullet", 1), ("combat", r"shoot", 1),
    # rocket controller
    ("rocket", r"RocketController", 16), ("rocket", r"RocketSimulationShared", 12), ("rocket", r"RocketSettings", 10),
    ("rocket", r"TorpedoControl", 10), ("rocket", r"DepthCharge", 10), ("rocket", r"GuidedBomb", 6),
    ("rocket", r"FireForget", 6), ("rocket", r"SetFireMissile", 6), ("rocket", r"SwappedOut", 6),
    ("rocket", r"nobulemWire", 10), ("rocket", r"VL_Missile", 5), ("rocket", r"VL_FastTraverse", 5),
    # vehicle
    ("vehicle", r"DestroyVehicle", 10), ("vehicle", r"DamageVehicle", 10), ("vehicle", r"OnVehicleType", 8),
    ("vehicle", r"Vehicle", 4), ("vehicle", r"vehicle", 2), ("vehicle", r"Hovercraft", 4), ("vehicle", r"Tank", 3),
    ("vehicle", r"Helicopter", 4), ("vehicle", r"Plane", 3), ("vehicle", r"Boat", 3), ("vehicle", r"Submarine", 5),
    ("vehicle", r"APC", 4), ("vehicle", r"MountInfoService", 8), ("vehicle", r"SeatWeld", 5),
    ("vehicle", r"VehicleAirdrop", 6), ("vehicle", r"Vehicle Workspace", 5), ("vehicle", r"turretGui", 3),
    ("vehicle", r"ejection seat", 4), ("vehicle", r"remoteUAV", 6),
    # automation
    ("automation", r"AutoSpin", 10), ("automation", r"Auto Spin", 10), ("automation", r"AutoQuest", 9),
    ("automation", r"AutoCapture", 10), ("automation", r"BuyPadsAfterFarm", 8), ("automation", r"TutorialCashRun", 8),
    ("automation", r"TutorialController", 6), ("automation", r"TutorialService", 5), ("automation", r"AutoFreeCamoSpins", 9),
    ("automation", r"AutoClaimQuestReward", 8), ("automation", r"AutoWeaponLoadout", 9), ("automation", r"AutoArmorLoadout", 9),
    ("automation", r"Auto Give Up", 8), ("automation", r"Research Status", 6), ("automation", r"Airstrike: Pick", 6),
    ("automation", r"Airdrop: ", 5), ("automation", r"Nuke: Pick", 5), ("automation", r"Nuke: Cooldown", 4),
    ("automation", r"NukeAutoEscape", 8), ("automation", r"AutoRepair", 6), ("automation", r"RepairCost", 3),
    ("automation", r"Waiting for the hand pump", 5), ("automation", r"Pump Multiplier", 5),
    ("automation", r"RedeemPromoCode", 5), ("automation", r"farming", 3), ("automation", r"Auto[A-Z][A-Za-z]+", 3),
    # quest / collect operations
    ("quest", r"Quest Status", 8), ("quest", r"AutoQuestEnabled", 4), ("quest", r"CollectOperation", 8),
    ("quest", r"Quest", 4), ("quest", r"quest", 3), ("quest", r"drone", 3), ("quest", r"Drone", 3),
    ("quest", r"CosmicFragment", 4), ("quest", r"fragment", 2), ("quest", r"Tasks", 3), ("quest", r"Remotes", 2),
    # carry / deposit
    ("carry", r"carryOwner", 8), ("carry", r"isHolding", 8), ("carry", r"PartCrate", 5),
    ("carry", r"Pickup", 5), ("carry", r"pickup", 3), ("carry", r"Deposit", 5), ("carry", r"deposit", 3),
    ("carry", r"MunitionBackpack", 8), ("carry", r"MunitionCarryHop", 8), ("carry", r"Munition", 3),
    ("carry", r"munition", 3), ("carry", r"Carried item", 6), ("carry", r"OilBarrel", 5),
    ("carry", r"carry", 2), ("carry", r"Carry", 2), ("carry", r"Carried", 2),
    # economy / tycoon
    ("economy", r"Tycoons", 5), ("economy", r"Tycoon", 4), ("economy", r"tycoon", 4),
    ("economy", r"PurchasedObjects", 5), ("economy", r"BuyPads", 6), ("economy", r"CashCollector", 6),
    ("economy", r"CollectorParts", 6), ("economy", r"Rebirths", 4), ("economy", r"leaderstats", 4),
    ("economy", r"UnpurchasedButtons", 5), ("economy", r"BuyPadsAfterFarm", 3), ("economy", r"ItemPriority", 4),
    ("economy", r"Rebirth", 2), ("economy", r"Upgrade", 2), ("economy", r"upgrade", 2),
    # inventory / cosmetics
    ("inventory", r"Backpack", 6), ("inventory", r"Loadout", 7), ("inventory", r"AutoWeaponLoadout", 3),
    ("inventory", r"AutoArmorLoadout", 3), ("inventory", r"TKAutoEquip", 6), ("inventory", r"Equip", 3),
    ("inventory", r"equip", 2), ("inventory", r"Armor", 4), ("inventory", r"Accessory", 6),
    ("inventory", r"Accessories", 5), ("inventory", r"Hat", 4), ("inventory", r"Shirt", 4),
    ("inventory", r"Pants", 4), ("inventory", r"ToolService", 5), ("inventory", r"Inventory", 5),
    ("inventory", r"WeaponBinds", 5), ("inventory", r"customGuns", 4), ("inventory", r"Tool", 2),
    # movement
    ("movement", r"bhop", 10), ("movement", r"minecraft", 8), ("movement", r"Strafing", 6),
    ("movement", r"Strafe", 6), ("movement", r"TKStreamMode", 4), ("movement", r"Velocity", 2),
    ("movement", r"Jump", 3), ("movement", r"Glide", 3), ("movement", r"Fly", 3),
    ("movement", r"Walking", 3), ("movement", r"Touch", 1), ("movement", r"KeyCode", 1),
    # camera
    ("camera", r"CameraGeneration", 6), ("camera", r"CameraDistance", 4), ("camera", r"TKSpectateDistance", 8),
    ("camera", r"NobulemTargetSpectate", 10), ("camera", r"NobulemStrafeThirdPerson", 8),
    ("camera", r"MinZoom", 6), ("camera", r"MaxZoom", 6), ("camera", r"MouseBehavior", 4),
    ("camera", r"CameraMode", 5), ("camera", r"CameraYaw", 3), ("camera", r"CameraPitch", 3),
    ("camera", r"CameraDist", 3), ("camera", r"Spectate", 3), ("camera", r"ThirdPerson", 3),
    ("camera", r"FreeCam", 3),
    # UI
    ("ui", r"UICorner", 8), ("ui", r"UIStroke", 8), ("ui", r"TextLabel", 5), ("ui", r"TextButton", 5),
    ("ui", r"ImageLabel", 5), ("ui", r"ScrollingFrame", 5), ("ui", r"GuiObject", 5),
    ("ui", r"ScreenGui", 5), ("ui", r"PlayerGui", 4), ("ui", r"SetText", 4), ("ui", r"SetValues", 3),
    ("ui", r"Frame", 2), ("ui", r"Window", 2), ("ui", r"Toggle", 2), ("ui", r"Slider", 2),
    ("ui", r"ObjectText", 3), ("ui", r"Status:", 2), ("ui", r"TextTransparency", 2),
    # notifications
    ("notifications", r"SendNotification", 10), ("notifications", r"Notify", 8), ("notifications", r"Notification", 6),
    ("notifications", r"BigIcon", 6), ("notifications", r"nobulem.wtf", 6),
    # duo
    ("duo", r"DuoOperation", 12), ("duo", r"duo", 6), ("duo", r"Duo", 6),
    ("duo", r"helper is on your team", 6), ("duo", r"partner", 3), ("duo", r"Partner", 3),
    # cloud/config
    ("cloud", r"nobulem-configs", 12), ("cloud", r"HttpService", 8), ("cloud", r"JSONEncode", 8),
    ("cloud", r"JSONDecode", 8), ("cloud", r"writefile", 8), ("cloud", r"readfile", 8),
    ("cloud", r"isfile", 6), ("cloud", r"X-Nobulem-Key", 10), ("cloud", r"Cloud", 5),
    ("cloud", r"cloud", 4), ("cloud", r"/market", 6), ("cloud", r"/share", 6),
    ("cloud", r"config", 2), ("cloud", r"Config", 2),
    # server hop
    ("serverhop", r"TeleportState", 10), ("serverhop", r"PlaceId", 8), ("serverhop", r"Looking for a new server", 10),
    ("serverhop", r"JobId", 8), ("serverhop", r"server hop", 10), ("serverhop", r"ServerHop", 8),
    ("serverhop", r"Teleport failed", 8), ("serverhop", r"low server", 6), ("serverhop", r"hop", 2),
    # diagnostics
    ("diagnostics", r"diagnostic", 6), ("diagnostics", r"Diagnostic", 6), ("diagnostics", r"DBG", 10),
    ("diagnostics", r"debug", 4), ("diagnostics", r"Worker", 5), ("diagnostics", r"worker", 4),
    ("diagnostics", r"Error - retrying", 6), ("diagnostics", r"Checking", 3), ("diagnostics", r"status\(", 2),
    # player
    ("player", r"GetPlayerFromCharacter", 5), ("player", r"IsFriendsWith", 5), ("player", r"friends", 3),
    ("player", r"Staff in server", 6), ("player", r"Staff", 3), ("player", r"Local Dead", 5),
    ("player", r"Downed", 4), ("player", r"ragdoll", 4), ("player", r"Respawn", 3), ("player", r"respawn", 3),
    ("player", r"Teammates", 4), ("player", r"Enemies", 3), ("player", r"HumanoidStateType", 4),
    ("player", r"Seated", 3), ("player", r"Humanoid", 2), ("player", r"Character", 2),
    ("player", r"UserId", 2), ("player", r"Health", 2), ("player", r"Players", 2),
    # world objects
    ("world", r"Collectibles Workspace", 8), ("world", r"Crate Workspace", 8), ("world", r"PartCrate", 2),
    ("world", r"CosmicFragment", 4), ("world", r"ProximityPrompt", 4), ("world", r"fireproximityprompt", 5),
    ("world", r"CapturePoint", 5), ("world", r"waypoint", 3), ("world", r"PurchasedObjects", 2),
    ("world", r"Workspace", 2), ("world", r"GetDescendants", 1), ("world", r"Collectible", 2),
    # utility
    ("utility", r"connections", 3), ("utility", r"objects", 3), ("utility", r"cleanups", 3),
    ("utility", r"clock", 2), ("utility", r"format", 2), ("utility", r"connect", 2),
    ("utility", r"cache", 2), ("utility", r"__mode", 2), ("utility", r"registry", 2),
    # second-tier coverage from the unknown/low-evidence review
    ("esp", r"HitMarker", 8), ("esp", r"HitEffect", 8), ("esp", r"Glow", 4), ("esp", r"VFX", 3),
    ("esp", r"ParticleEmitter", 5), ("esp", r"ClearShapes", 5), ("esp", r"Dome", 2),
    ("inventory", r"animatedGunSkins", 8), ("inventory", r"SK_Enable", 6), ("inventory", r"CustomVFX", 4),
    ("inventory", r"Riot Shield", 6), ("inventory", r"Camo", 2), ("inventory", r"Skins", 3),
    ("combat", r"TurretSystem", 6), ("combat", r"TurretController", 6), ("combat", r"CustomGuns", 5),
    ("combat", r"GetRocketModel", 5), ("combat", r"BSpeed", 4), ("combat", r"BDrop", 4),
    ("combat", r"victimSpot", 4), ("combat", r"VirtualInputManager", 5), ("combat", r"mouse1", 5),
    ("combat", r"LookVector", 2), ("combat", r"Turret", 2), ("combat", r"ACS_", 4),
    ("aimbot", r"TargetList", 8), ("aimbot", r"targetListAdded", 5), ("aimbot", r"lockAdded", 4),
    ("automation", r"ActionText", 4), ("automation", r"repair", 2), ("automation", r"Repair", 2),
    ("automation", r"Oil & Gas", 6), ("automation", r"oil", 2), ("automation", r"drill", 3),
    ("automation", r"not enough Parts", 4), ("automation", r"owns no", 4), ("automation", r"request", 1),
    ("vehicle", r"MountController", 8), ("vehicle", r"AllPlayerMounts", 6), ("vehicle", r"CurrentlyRiding", 4),
    ("vehicle", r"Game Systems", 4), ("vehicle", r"ejection", 3),
    ("quest", r"Progress", 3), ("quest", r"Completed", 2), ("quest", r"Collect", 2),
    ("movement", r"TKVoid", 6), ("movement", r"velocity", 2), ("movement", r"Motion", 3),
    ("movement", r"Voided", 3),
    ("player", r"Faction", 4), ("player", r"PersonalFaction", 4), ("player", r"Riot Shield", 2),
    ("ui", r"Set3dRenderingEnabled", 5), ("ui", r"TextButton", 4), ("ui", r"Mouse", 1),
    ("utility", r"FPS cap", 6), ("utility", r"fpsChanged", 5), ("utility", r"Executor", 5),
    ("utility", r"Modules", 3), ("utility", r"Operations", 3), ("utility", r"Settings", 2),
    ("utility", r"history", 3), ("utility", r"fromRGB", 5), ("utility", r"Color3", 2),
    ("utility", r"RaycastParams", 3), ("utility", r"FilterDescendantsInstances", 3),
    ("utility", r"clone", 2), ("utility", r"original", 2), ("utility", r"hadValue", 3),
    ("economy", r"oil", 1), ("economy", r"Owner", 1), ("economy", r"Shield", 2),
    ("diagnostics", r"retry", 2), ("diagnostics", r"status", 1),
]

COMPILED_RULES = [(cat, re.compile(pat), w) for cat, pat, w in RULES]

GENERIC_WORDS = {
    "table", "function", "Instance", "Value", "Parent", "FindFirstChild", "GetAttribute", "Position",
    "Magnitude", "clock", "string", "number", "format", "floor", "Enabled", "Visible", "GetChildren",
    "GetDescendants", "BasePart", "Humanoid", "CFrame", "Vector3", "Model", "Tool", "Backpack",
    "SetText", "WaitForChild", "Knit", "Packages", "IsDescendantOf", "Name", "new", "insert", "remove",
    "concat", "unpack", "pcall", "lower", "SetValue", "GetValue", "GetState", "Enabled", "Disabled",
    "Parent", "Position", "Character", "HumanoidRootPart", "Instance", "boolean", "type", "true", "false",
    "FindFirstChildOfClass", "FindFirstChildWhichIsA", "GetPivot", "Destroy", "Remove", "Connect",
    "disconnect", "Disconnect", "Value", "Values", "raise", "Wait", "match", "gsub", "sub", "byte",
    "char", "rep", "split", "time", "tick", "os", "task", "spawn", "delay", "defer", "xpcall",
    "error", "warn", "print", "select", "next", "pairs", "ipairs", "typeof", "rawget", "rawset",
    "setmetatable", "getmetatable", "GetService", "Workspace", "Players", "ReplicatedStorage",
    "ServerStorage", "ReplicatedFirst", "ServerScriptService", "PlayerGui", "PlayerScripts",
}


def read_index():
    rows = list(csv.DictReader(open(AG / "cleaner_index.tsv", encoding="utf-8"), delimiter="\t"))
    return [r for r in rows if r["category"] == "proto"]


def load_bodies(rows):
    lines = (AG / "clean_candidate.lua").read_text(encoding="utf-8").split("\n")
    # 1-based candidate_line -> zero-based line index; entries are in file order.
    row_by_line = sorted(((int(r["candidate_line"]), r["key"].strip("[]")) for r in rows))
    bodies = {}
    for i, (ln, key) in enumerate(row_by_line):
        start = ln - 1
        end = row_by_line[i + 1][0] - 1 if i + 1 < len(row_by_line) else len(lines)
        # trim trailing blank/comment lines that belong to the next entry
        while end > start and (lines[end - 1].startswith("--") or not lines[end - 1].strip()):
            end -= 1
        bodies[key] = "\n".join(lines[start:end])
    return bodies


def load_strings():
    out = defaultdict(list)
    path = AG / "strings.txt"
    if not path.exists():
        return out
    for line in path.read_text(encoding="utf-8", errors="replace").splitlines():
        if line.startswith("#") or line.startswith("owner\t"):
            continue
        p = line.split("\t", 2)
        if len(p) == 3 and p[0].startswith("proto:"):
            out[p[0][6:]].append(p[2])
    return out


def score_proto(text):
    scores = defaultdict(float)
    hits = defaultdict(list)
    for cat, rx, w in COMPILED_RULES:
        n = len(rx.findall(text))
        if n:
            scores[cat] += w * min(n, 5)
            if len(hits[cat]) < 4 and rx.pattern not in hits[cat]:
                hits[cat].append(rx.pattern.replace("\\", ""))
    return scores, hits


def split_hints(h):
    return [x.strip().strip('"') for x in h.split(",") if x.strip()]


SLUG_FILLER = {"the", "a", "an", "of", "in", "on", "at", "to", "for", "is", "are", "be", "not", "no", "none",
                "your", "my", "our", "and", "or", "if", "then", "else", "with", "from", "by", "as", "it", "this",
                "that", "could", "get", "set", "waiting", "wait", "checking", "looking", "use", "using", "current"}


def slugify(s):
    s = re.sub(r"([a-z0-9])([A-Z])", r"\1_\2", s)
    s = re.sub(r"[^A-Za-z0-9]+", "_", s).strip("_").lower()
    parts = [p for p in s.split("_") if p and p not in SLUG_FILLER]
    s = "_".join(parts)
    s = re.sub(r"_+", "_", s)
    return s[:42].strip("_")


def pick_slug(key, hints_tokens, strings, category, body):
    # 1) most distinctive hint token (quoted phrase or CamelCase token)
    stop = GENERIC_WORDS | {"proto", "high", "low", "medium", "Wait", "Waiting", "error", "string", "the", "for", "your", "from", "with", "and", "not", "none", "None", "true", "false"}
    cands = []
    for tok in hints_tokens:
        t = tok.strip()
        if len(t) < 4 or t in stop:
            continue
        # score: identifier-like / CamelCase / contains digit or underscore / short phrase
        sc = 0
        if re.search(r"[a-z][A-Z]", t) or re.search(r"[A-Z][a-z]+[A-Z]", t):
            sc += 6
        if " " in t:
            sc += 2 if len(t) <= 26 else -1
        if "_" in t:
            sc += 3
        if t[0].isupper() and " " not in t:
            sc += 2
        if re.search(r"[0-9%]", t):
            sc -= 1
        sc += min(len(t), 24) / 12.0
        cands.append((sc, t))
    for s in strings:
        t = s.strip()
        if 4 <= len(t) <= 60 and not t.startswith("http") and t not in stop:
            if re.search(r"[A-Za-z]{3}", t):
                cands.append((1.5 + min(len(t), 30) / 15.0, t))
    # identifiers from upvalue calls/method names (e.g., Notify, SetText, FireGun)
    for m in re.finditer(r"(?:up_\d+|arg\d+|v\d+)\s*[:.]\s*([A-Za-z_][A-Za-z0-9_]{3,})", body):
        t = m.group(1)
        if t not in stop and not t.startswith("Find") and t not in ("GetAttribute", "GetChildren", "GetDescendants"):
            cands.append((2.5, t))
    cands.sort(key=lambda x: (-x[0], -len(x[1])))
    if cands:
        slug = slugify(cands[0][1])
        if slug and len(slug) >= 4:
            return slug
    return f"proto_{key}"


def make_name(category, slug, key):
    slug = slugify(slug)
    cat = category.replace("_", "")
    # avoid duplicated category prefix
    if category in slug.split("_") or slug.startswith(category):
        name = slug
    else:
        name = f"{category}_{slug}"
    name = re.sub(r"[^A-Za-z0-9_]", "_", name)
    if not re.match(r"[A-Za-z_]", name):
        name = "proto_" + name
    name = re.sub(r"_+", "_", name).strip("_")[:52]
    if len(name) < 6:
        name = f"{name}_{key}"
    return name


def evidence_line(key, r, hints_tokens, strings, scores, hits, category):
    parts = []
    top = sorted(scores.items(), key=lambda kv: -kv[1])[:3]
    if top and top[0][1] > 0:
        parts.append("score " + ", ".join(f"{c}={v:g}" for c, v in top))
    limited = [t for t in hints_tokens if len(t) >= 4][:8]
    if limited:
        parts.append("hints: " + ", ".join(limited))
    str_limited = [s.replace("\t", " ").replace("\n", " ")[:60] for s in strings[:3] if s.strip()]
    if str_limited:
        parts.append("strs: " + " | ".join(str_limited))
    parts.append(f"size={r['orig_bytes']}B")
    return "; ".join(parts).replace("\t", " ").replace("\n", " ")


def main():
    rows = read_index()
    bodies = load_bodies(rows)
    proto_strings = load_strings()

    results = []
    used_names = {}
    for r in rows:
        key = r["key"].strip("[]")
        hints = r["hints"]
        hints_tokens = split_hints(hints)
        body = bodies.get(key, "")
        strings = proto_strings.get(key, [])
        text = body + "\n" + hints + "\n" + "\n".join(strings)
        scores, hits = score_proto(text)
        k = int(key)
        if k in OVERRIDES:
            cat, name, conf, ev = OVERRIDES[k]
            base_ev = ev
            evidence = base_ev + "; " + evidence_line(key, r, hints_tokens, strings, scores, hits, cat)
        else:
            ranked = sorted(scores.items(), key=lambda kv: -kv[1])
            if ranked and ranked[0][1] > 0:
                cat, top = ranked[0]
                second = ranked[1][1] if len(ranked) > 1 else 0
                ratio = top / second if second > 0 else 3.0
                if top >= 12 and ratio >= 1.35:
                    conf = "high"
                elif top >= 5:
                    conf = "medium"
                else:
                    conf = "low"
            else:
                # No keyword rule matched. Small protos with only generic hints are
                # almost always helpers (clamp, defer, Value forwarding, ...); keep
                # "unknown" only for entries with no literal/hint evidence at all.
                cat, top = ("unknown" if not hints_tokens and not strings else "utility"), 0
                conf = "low"
            if conf == "low" and not hints_tokens and not strings:
                cat = "unknown"
            slug = pick_slug(key, hints_tokens, strings, cat, body)
            name = make_name(cat, slug, key)
            evidence = evidence_line(key, r, hints_tokens, strings, scores, hits, cat)
        # unique names
        if name in used_names and used_names[name] != key:
            name = f"{name}_{key}"
        used_names[name] = key
        results.append({
            "key": key, "category": cat, "suggested_name": name, "confidence": conf,
            "evidence": evidence, "orig_bytes": int(r["orig_bytes"]), "hints": hints,
            "manual": k in OVERRIDES,
        })

    # write TSV
    with open(AG / "proto_catalog.tsv", "w", encoding="utf-8", newline="") as f:
        w = csv.writer(f, delimiter="\t", lineterminator="\n")
        w.writerow(["key", "category", "suggested_name", "confidence", "evidence"])
        for res in results:
            w.writerow([res["key"], res["category"], res["suggested_name"], res["confidence"], res["evidence"]])

    # semantic names TSV: manual + high-confidence, sorted by size desc, max 120
    sem = [r for r in results if r["manual"] or r["confidence"] == "high"]
    sem.sort(key=lambda x: -x["orig_bytes"])
    sem = sem[:120]
    with open(AG / "proto_semantic_names.tsv", "w", encoding="utf-8", newline="") as f:
        w = csv.writer(f, delimiter="\t", lineterminator="\n")
        w.writerow(["key", "suggested_name", "reason"])
        for r in sem:
            w.writerow([r["key"], r["suggested_name"], r["evidence"]])

    # markdown catalog
    by_cat = Counter(r["category"] for r in results)
    by_conf = Counter(r["confidence"] for r in results)
    lines = []
    lines.append("# Proto catalog - semantic grouping of the 1,044 recovered functions\n")
    lines.append("Generated by `agents/tagger.py` (static heuristic plus manual overrides for the largest/clearest functions; no code executed).\n")
    lines.append(f"- Total protos: **{len(results)}**")
    lines.append(f"- Confidence: high **{by_conf['high']}**, medium **{by_conf['medium']}**, low **{by_conf['low']}**")
    lines.append(f"- Manual evidence-checked overrides: **{sum(1 for r in results if r['manual'])}**")
    lines.append(f"- Machine-readable table: `agents/proto_catalog.tsv` (all 1,044 rows)")
    lines.append(f"- Top semantic names: `agents/proto_semantic_names.tsv` ({len(sem)} rows)\n")
    lines.append("## Category counts\n")
    lines.append("| Category | Protos |")
    lines.append("|---|---:|")
    for c, n in by_cat.most_common():
        lines.append(f"| {c} | {n} |")
    lines.append("\n## Largest 160 protos (one-line purpose)\n")
    lines.append("| Key | Bytes | Category | Suggested name | Conf | Purpose / evidence |")
    lines.append("|---|---:|---|---|---|---|")
    top_by_size = sorted(results, key=lambda x: -x["orig_bytes"])[:160]
    for r in top_by_size:
        ev = r["evidence"].replace("|", "/")
        # purpose: manual first clause or hints
        if r["manual"]:
            purpose = ev.split("; score")[0]
        else:
            purpose = r["hints"][:110] if r["hints"] else "(no literal hints)"
        lines.append(f"| {r['key']} | {r['orig_bytes']} | {r['category']} | `{r['suggested_name']}` | {r['confidence']} | {purpose.replace('|', '/')} |")
    lines.append("\n## High-confidence semantic names (grouped by category)\n")
    high = [r for r in results if r["confidence"] == "high"]
    high.sort(key=lambda x: (x["category"], -x["orig_bytes"]))
    cur = None
    for r in high:
        if r["category"] != cur:
            cur = r["category"]
            lines.append(f"\n### {cur}\n")
        lines.append(f"- `{r['key']}` -> `{r['suggested_name']}` - {r['evidence'][:180]}")
    lines.append("\n## Notes and limits\n")
    lines.append("- Categories and names are inferred statically from string literals, Roblox API field names, method calls and upvalue usage; confidence reflects strength of evidence, not runtime verification.")
    lines.append("- Automated names for low-confidence protos are placeholders derived from their strongest hint token and category prefix; use `agents/proto_catalog.tsv` to filter/rename.")
    lines.append("- The tagger does not change `agents/clean_candidate.lua` or the final script.")
    (AG / "proto_catalog.md").write_text("\n".join(lines) + "\n", encoding="utf-8")

    print(f"wrote proto_catalog.tsv ({len(results)} rows), proto_semantic_names.tsv ({len(sem)} rows), proto_catalog.md")
    print("categories:", dict(by_cat.most_common()))
    print("confidence:", dict(by_conf))
    # print a small preview sorted by size
    for r in sorted(results, key=lambda x: -x["orig_bytes"])[:15]:
        print(f"  {r['key']:>6} {r['orig_bytes']:5d} {r['category']:13s} {r['confidence']:6s} {r['suggested_name']}")


if __name__ == "__main__":
    main()
