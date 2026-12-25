class_name GasPack
extends RefCounted
## The flamer's gas: a bottle on a pack frame, strapped to the back of whoever carries
## the lance, and the rubber hose from its regulator round to the lance's tail. Hide the
## pack (or the lance) and the hose goes with it.

const HOSE := 1.35

## Strapped to this rig, with its hose to `lance` (HordeArms.model("flamer")); `body` is
## what turns with whoever's wearing it. Gives the pack.
static func wear(rig: CharacterRig, lance: Node3D, body: Node3D) -> Node3D:
	var g := Held.wear(rig, "gasbottle", "pack")
	if g == null:
		g = Node3D.new()
		var tin := Geo.cyl(g, 0.09, 0.45, Color.WHITE, Vector3(0.0, 0.0, 0.26))
		tin.material_override = Look.flat_mat(Color(0.5, 0.12, 0.08), 0.5)
		rig.attach_at("chest", g, Held.WORN_AT)
		return g
	var out := g.get_node("Thing").get_node_or_null("Hose") as Node3D
	if out != null and lance != null and lance.has_node("Hose"):
		g.add_child(Hose.between(out, lance.get_node("Hose"), body, HOSE * rig.global_basis.get_scale().x, 0.0115))
	return g
