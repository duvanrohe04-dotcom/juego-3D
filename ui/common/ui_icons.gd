class_name UIIcons
extends RefCounted
## Iconos propios del juego, dibujados como SVG en código (sin archivos de imagen).
## Se generan en blanco una sola vez y se tiñen con `modulate` o con los colores
## de icono del botón. Uso: UIIcons.get_icon("star", 32)

const SHAPES := {
	"music": '<path d="M9 3.5 L21 1.5 V16 A3.4 3.4 0 1 1 18.2 12.9 V6.2 L11.8 7.3 V18.5 A3.4 3.4 0 1 1 9 15.4 Z"/>',
	"music_off": '<path fill-opacity="0.5" d="M9 3.5 L21 1.5 V16 A3.4 3.4 0 1 1 18.2 12.9 V6.2 L11.8 7.3 V18.5 A3.4 3.4 0 1 1 9 15.4 Z"/><path d="M3 3.6 L20.4 21" stroke="#fff" stroke-width="2.6" stroke-linecap="round" fill="none"/>',
	"speaker": '<path d="M2.5 9 H7 L12.5 4.5 V19.5 L7 15 H2.5 Z"/><path d="M15.6 8.6 A4.8 4.8 0 0 1 15.6 15.4 M18.4 5.6 A9 9 0 0 1 18.4 18.4" fill="none" stroke="#fff" stroke-width="2.2" stroke-linecap="round"/>',
	"speaker_off": '<path fill-opacity="0.5" d="M2.5 9 H7 L12.5 4.5 V19.5 L7 15 H2.5 Z"/><path d="M15.5 9 L21.5 15 M21.5 9 L15.5 15" stroke="#fff" stroke-width="2.4" stroke-linecap="round" fill="none"/>',
	"play": '<path d="M7 3.5 L20.5 12 L7 20.5 Z"/>',
	"back": '<path d="M15.5 3.5 L7 12 L15.5 20.5 L18.5 17.5 L13 12 L18.5 6.5 Z"/>',
	"next": '<path d="M8.5 3.5 L17 12 L8.5 20.5 L5.5 17.5 L11 12 L5.5 6.5 Z"/>',
	"star": '<path d="M12 1.8 L14.9 8.5 L22.2 9.2 L16.7 14 L18.3 21.2 L12 17.4 L5.7 21.2 L7.3 14 L1.8 9.2 L9.1 8.5 Z"/>',
	"spark": '<path d="M12 1 L14.2 9.8 L23 12 L14.2 14.2 L12 23 L9.8 14.2 L1 12 L9.8 9.8 Z"/>',
	"lock": '<path d="M5.5 10 H18.5 V21.5 H5.5 Z M8 10 V7.5 A4 4 0 0 1 16 7.5 V10 H13.8 V7.5 A1.8 1.8 0 0 0 10.2 7.5 V10 Z"/><circle cx="12" cy="15.2" r="1.7" fill="#000" fill-opacity="0.55"/>',
	"crown": '<path d="M2.5 18 L4 6.5 L8.8 11.2 L12 4 L15.2 11.2 L20 6.5 L21.5 18 Z M2.5 19.5 H21.5 V22 H2.5 Z"/>',
	"bolt": '<path d="M13.5 1.5 L3.5 14 H11 L9.5 22.5 L20.5 9 H13 Z"/>',
	"swords": '<path d="M3 2.5 H6.5 L17.5 13.5 L15 16 L4 5 Z M21 2.5 H17.5 L6.5 13.5 L9 16 L20 5 Z M14 17.5 L17.5 14 L21.5 18 L18 21.5 Z M10 17.5 L6.5 14 L2.5 18 L6 21.5 Z"/>',
	"user": '<circle cx="12" cy="7.5" r="4.6"/><path d="M2.8 21.5 C2.8 15.2 7.4 13.4 12 13.4 C16.6 13.4 21.2 15.2 21.2 21.5 Z"/>',
	"exit": '<path d="M3.5 2.5 H13.5 V7 H11 V5 H6 V19 H11 V17 H13.5 V21.5 H3.5 Z M15 6.5 L21.5 12 L15 17.5 V14 H8.5 V10 H15 Z"/>',
	"check": '<path d="M3 12.5 L6.4 9.1 L9.8 12.5 L17.6 4.7 L21 8.1 L9.8 19.3 Z"/>',
	"cross": '<path d="M5 2.5 L12 9.5 L19 2.5 L21.5 5 L14.5 12 L21.5 19 L19 21.5 L12 14.5 L5 21.5 L2.5 19 L9.5 12 L2.5 5 Z"/>',
	"trophy": '<path d="M6.5 2.5 H17.5 V9 A5.5 5.5 0 0 1 6.5 9 Z M10.8 14.2 H13.2 V17.5 H16.5 V21 H7.5 V17.5 H10.8 Z"/><path d="M6.5 4.5 H3 V7 A4 4 0 0 0 6.8 11 M17.5 4.5 H21 V7 A4 4 0 0 1 17.2 11" fill="none" stroke="#fff" stroke-width="1.8"/>',
	"edit": '<path d="M3.5 17 L14.8 5.7 L18.3 9.2 L7 20.5 H3.5 Z M16.3 4.2 L18 2.5 L21.5 6 L19.8 7.7 Z"/>',
	"shield": '<path d="M12 1.5 L20.5 4.8 V11 C20.5 16.6 16.8 20.3 12 22.5 C7.2 20.3 3.5 16.6 3.5 11 V4.8 Z"/>',
	"clock": '<circle cx="12" cy="12" r="9" fill="none" stroke="#fff" stroke-width="2.6"/><path d="M10.8 5.5 H13.2 V11 L17 14.8 L15.3 16.5 L10.8 12 Z"/>',
	"map": '<path d="M2.5 5.5 L8.5 2.5 L15.5 5.5 L21.5 2.5 V18.5 L15.5 21.5 L8.5 18.5 L2.5 21.5 Z" fill="none" stroke="#fff" stroke-width="2.2" stroke-linejoin="round"/><path d="M8.5 2.5 V18.5 M15.5 5.5 V21.5" stroke="#fff" stroke-width="2"/>',
	"planet": '<circle cx="12" cy="12" r="6.2"/><ellipse cx="12" cy="12" rx="11" ry="3.6" fill="none" stroke="#fff" stroke-width="1.8" transform="rotate(-20 12 12)"/>',
	"skull": '<path d="M12 2 C6.8 2 3.5 5.6 3.5 10.2 C3.5 13.2 5 15.3 7 16.4 V20.5 H17 V16.4 C19 15.3 20.5 13.2 20.5 10.2 C20.5 5.6 17.2 2 12 2 Z"/><circle cx="8.6" cy="10.8" r="2.3" fill="#000" fill-opacity="0.7"/><circle cx="15.4" cy="10.8" r="2.3" fill="#000" fill-opacity="0.7"/>',
	"fist": '<path d="M5 9 C5 7.3 6.2 6.5 7.4 6.5 C7.6 5 8.7 4.2 9.9 4.2 C10.6 3.3 11.6 2.8 12.6 3 C13.5 2.4 14.6 2.4 15.4 3.1 C17.3 3.1 18.5 4.4 18.5 6.3 V13.5 C18.5 17.5 16 20.5 12 21.5 H8.5 C6.5 21.5 5 20 5 18 Z"/>',
	"retry": '<path d="M12 4 A8 8 0 1 0 20 12" fill="none" stroke="#fff" stroke-width="2.8"/><path d="M10.5 0.3 L16.8 4 L10.5 7.7 Z"/>',
	"pause": '<rect x="5.5" y="3.5" width="4.6" height="17" rx="1"/><rect x="13.9" y="3.5" width="4.6" height="17" rx="1"/>',
	"keys": '<path d="M2 6 H22 V18.5 H2 Z" fill="none" stroke="#fff" stroke-width="2"/><rect x="4.6" y="8.6" width="2.6" height="2.4"/><rect x="8.6" y="8.6" width="2.6" height="2.4"/><rect x="12.6" y="8.6" width="2.6" height="2.4"/><rect x="16.6" y="8.6" width="2.6" height="2.4"/><rect x="7" y="13.4" width="10" height="2.4"/>',
	"palette": '<path d="M12 2.5 C6.5 2.5 2.5 6.6 2.5 11.6 C2.5 16.8 6.6 21.5 11.3 21.5 C13 21.5 13.6 20.4 13 19.1 C12.3 17.6 13.2 16.2 14.8 16.2 H17 C19.6 16.2 21.5 14.3 21.5 11.4 C21.5 6.4 17.3 2.5 12 2.5 Z"/><circle cx="7.4" cy="11.5" r="1.6" fill="#000" fill-opacity="0.6"/><circle cx="10" cy="7" r="1.6" fill="#000" fill-opacity="0.6"/><circle cx="15" cy="7.2" r="1.6" fill="#000" fill-opacity="0.6"/>',
	"gear": '<circle cx="12" cy="12" r="5.6" fill="none" stroke="#fff" stroke-width="3.4"/><g><rect x="10.4" y="1.2" width="3.2" height="4.6"/><rect x="10.4" y="18.2" width="3.2" height="4.6"/><rect x="1.2" y="10.4" width="4.6" height="3.2"/><rect x="18.2" y="10.4" width="4.6" height="3.2"/><rect x="10.4" y="1.2" width="3.2" height="4.6" transform="rotate(45 12 12)"/><rect x="10.4" y="18.2" width="3.2" height="4.6" transform="rotate(45 12 12)"/><rect x="1.2" y="10.4" width="4.6" height="3.2" transform="rotate(45 12 12)"/><rect x="18.2" y="10.4" width="4.6" height="3.2" transform="rotate(45 12 12)"/></g>',
}

static var _cache := {}


## Textura blanca del icono `kind` (ver SHAPES) de `size` píxeles.
static func get_icon(kind: String, size := 32) -> Texture2D:
	var key := "%s@%d" % [kind, size]
	if _cache.has(key):
		return _cache[key]
	var shape: String = SHAPES.get(kind, SHAPES["spark"])
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="24" height="24" viewBox="0 0 24 24"><g fill="#fff">%s</g></svg>' % shape
	var texture := _from_svg(svg, size / 24.0)
	_cache[key] = texture
	return texture


## Cresta hexagonal del emblema (con degradado y anillo de constelación).
static func crest(color: Color, size := 128) -> Texture2D:
	var key := "crest_%s@%d" % [color.to_html(false), size]
	if _cache.has(key):
		return _cache[key]
	var light := color.lightened(0.35).to_html(false)
	var mid := color.darkened(0.55).to_html(false)
	var dark := color.darkened(0.85).to_html(false)
	var rim := color.to_html(false)
	var points := PackedStringArray()
	var inner := PackedStringArray()
	var dots := ""
	for i in 6:
		var a := deg_to_rad(-90.0 + 60.0 * i)
		points.append("%.2f,%.2f" % [50.0 + cos(a) * 46.0, 50.0 + sin(a) * 46.0])
		inner.append("%.2f,%.2f" % [50.0 + cos(a) * 38.0, 50.0 + sin(a) * 38.0])
		dots += '<circle cx="%.2f" cy="%.2f" r="2.6" fill="#%s"/>' % [50.0 + cos(a) * 46.0, 50.0 + sin(a) * 46.0, light]
	var svg := '<svg xmlns="http://www.w3.org/2000/svg" width="100" height="100" viewBox="0 0 100 100">' \
		+ '<defs><linearGradient id="g" x1="0" y1="0" x2="0.3" y2="1"><stop offset="0" stop-color="#%s"/><stop offset="1" stop-color="#%s"/></linearGradient></defs>' % [mid, dark] \
		+ '<polygon points="%s" fill="url(#g)" stroke="#%s" stroke-width="4"/>' % [" ".join(points), rim] \
		+ '<polygon points="%s" fill="none" stroke="#%s" stroke-opacity="0.45" stroke-width="1.5"/>' % [" ".join(inner), light] \
		+ dots + '</svg>'
	var texture := _from_svg(svg, size / 100.0)
	_cache[key] = texture
	return texture


static func _from_svg(svg: String, scale: float) -> Texture2D:
	var image := Image.new()
	if image.load_svg_from_string(svg, scale) != OK:
		image = Image.create(maxi(1, int(24 * scale)), maxi(1, int(24 * scale)), false, Image.FORMAT_RGBA8)
	return ImageTexture.create_from_image(image)
