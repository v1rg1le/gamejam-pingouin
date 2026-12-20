extends RefCounted
class_name HookAssist
# =============================================================================
#  [VISÉE 2.40] Aide à la visée du grappin (« cône de sécurité »)
# -----------------------------------------------------------------------------
#  Demande de l'équipe (20/12) : « si le vrai ne grappine pas, mais qu'à 5° à
#  côté on aurait touché, on grappine quand même ce qu'on aurait touché
#  (toujours le plus proche de Pinpouin s'il y en a plusieurs) ». Choix faits
#  ensuite (captures « 20-aide-visee-grappin » validées) :
#   - ouverture réglable (Options → GRAPPIN) : Auto = 5° sur PC, 10° sur
#     téléphone, 20° en mode enfant ; ou Aucune / 5° / 10° / 15° / 20°
#     (Settings.hook_assist_deg) ;
#   - les PRISES passent avant le reste (blocs de glace « poisson », boules de
#     glace, groupe grapple_hold) : sinon, en visant un bloc au-dessus du vide,
#     la pente juste sous Pinpouin, plus proche, aurait « gagné » et l'aurait
#     tiré dans le sol ;
#   - [option] les prises DEVANT (dans le sens de la course) d'abord : une
#     prise derrière ralentit ;
#   - le plus proche de Pinpouin départage ;
#   - [option] MARGE DE PRÈS : avec un angle seul, l'aide ne pardonne presque
#     rien de près (5° à 200 px = 17 px) ; une surface à moins de NEAR_MARGIN px
#     de la ligne de visée compte aussi (tirs courts, cavernes, plafonds) ;
#   - partout : clavier / souris, manette et tactile (pas pour les bots
#     d'Avalanche !, qui ont leurs propres erreurs de visée) ;
#   - le style « Pointillés » et le « Viseur » montrent où le crochet va
#     VRAIMENT se planter (AimIndicator.gd), et le contour de la prise visée
#     s'allume (HookHighlight.gd), avec ce même calcul ;
#   - [option] TIR TAMPONNÉ : un tir qui ne tiendrait pas est redirigé si, dans
#     les BUFFER_TIME s qui suivent, une surface accrochable arrive dans la
#     visée (Player._update_hook_buffer).
#  Rien ne change quand la visée touche déjà quelque chose d'accrochable : le
#  crochet part exactement où l'on vise.
#
#  Comment : un rayon dans la direction visée, de la portée du grappin (comme
#  le vrai crochet, même masque de collision). S'il ne touche rien, ou touche
#  de la roche qui ne tient pas (groupe « no_hook », cavernes), on lance des
#  rayons tous les ASSIST_STEP degrés de part et d'autre, et le crochet part
#  vers la meilleure surface accrochable trouvée.
# =============================================================================

const ASSIST_STEP := 1.0      # degrés entre deux rayons d'essai
const NEAR_MARGIN := 40.0     # px : marge minimale de près (option)
const NEAR_SCAN_MAX := 25.0   # degrés au plus testés pour la marge de près
const BUFFER_TIME := 0.15     # s : durée du tir tamponné (option)
const BONUS_NOT_HOLD := 100000.0   # (score) une surface qui n'est pas une prise passe après
const BONUS_BEHIND := 50000.0      # (score) une prise derrière passe après une prise devant


## Direction de tir par défaut quand on ne vise pas (même valeur que les états
## du grappin : avant + haut).
static func default_dir(player) -> Vector2:
	return Vector2(500 * player.facing, -500)


## Où partirait le crochet tiré dans la direction `dir` depuis le grappin du
## joueur `player`. Renvoie :
##   dir      : direction à donner au crochet (corrigée par l'aide, ou pas)
##   point    : où il se plantera (ou bout de portée si rien)
##   ok       : vrai s'il tiendra (surface accrochable touchée)
##   hit      : vrai s'il touche quelque chose (même de la roche qui ne tient pas)
##   hold     : vrai si c'est une prise (bloc, boule de glace)
##   collider : ce qu'il touche (ou null)
##   assisted : vrai si l'aide a corrigé la visée
static func resolve(player, dir: Vector2) -> Dictionary:
	var d := dir.normalized() if dir != Vector2.ZERO else default_dir(player).normalized()
	var chain = player.chain
	var origin: Vector2 = chain.global_position
	var reach: float = chain.distance_max
	var tip: Node = chain.get_node_or_null("Tip")
	var mask: int = tip.collision_mask if tip != null and "collision_mask" in tip else player.collision_mask
	var space: PhysicsDirectSpaceState2D = player.get_world_2d().direct_space_state
	var first := _ray(space, origin, d, reach, mask, player)
	var out := {"dir": d, "point": first.get("position", origin + d * reach),
		"ok": first.get("ok", false), "hit": not first.is_empty(), "hold": first.get("hold", false),
		"collider": first.get("collider", null), "assisted": false}
	if out.ok:
		return out   # la vraie visée accroche : on ne touche à rien
	if "is_bot" in player and player.is_bot:
		return out
	var max_deg: float = Settings.hook_assist_deg()
	if max_deg <= 0.0:
		return out
	var near: bool = Settings.hook_assist_near
	var scan: float = maxf(max_deg, NEAR_SCAN_MAX if near else 0.0)
	# sens de la course : la vitesse si on avance vraiment, sinon le regard
	var fwd: float = float(player.facing)
	if absf(player._velocity.x) > 80.0:
		fwd = signf(player._velocity.x)
	var best := {}
	var best_score := INF
	var a := ASSIST_STEP
	while a <= scan + 0.001:
		for side in [-1.0, 1.0]:
			var dd := d.rotated(deg_to_rad(a * side))
			var r := _ray(space, origin, dd, reach, mask, player)
			if r.is_empty() or not r.ok:
				continue
			var dist: float = origin.distance_to(r.position)
			# dans le cône, ou (option) à moins de NEAR_MARGIN px de la visée
			if a > max_deg + 0.001 and not (near and dist * sin(deg_to_rad(a)) <= NEAR_MARGIN):
				continue
			var score: float = dist
			if not r.hold:
				score += BONUS_NOT_HOLD
			if Settings.hook_assist_forward and (r.position.x - origin.x) * fwd < 0.0:
				score += BONUS_BEHIND
			if score < best_score:
				best_score = score
				best = r
				best["dir"] = dd
		a += ASSIST_STEP
	if best.is_empty():
		return out
	return {"dir": best.dir, "point": best.position, "ok": true, "hit": true, "hold": best.hold,
		"collider": best.collider, "assisted": true}


## Un rayon du grappin : {} si rien, sinon {position, ok (accrochable), hold (prise), collider}.
static func _ray(space: PhysicsDirectSpaceState2D, origin: Vector2, d: Vector2, reach: float, mask: int, player) -> Dictionary:
	var q := PhysicsRayQueryParameters2D.create(origin, origin + d * reach, mask, [player.get_rid()])
	var r := space.intersect_ray(q)
	if r.is_empty():
		return {}
	var c = r.collider
	return {"position": r.position, "ok": c != null and not c.is_in_group("no_hook"), "hold": is_hold(c), "collider": c}


## Est-ce une prise (bloc de glace « poisson », boule de glace…) ?
static func is_hold(c) -> bool:
	return c != null and (str(c.scene_file_path).contains("StaticBody2DFish") or c.is_in_group("grapple_hold"))
