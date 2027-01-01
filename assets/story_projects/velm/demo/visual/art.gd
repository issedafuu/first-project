extends RefCounted

# Vector scenery for the bundled story. All layers share a 1200 × 420 stage.
const SIZE = Vector2(1200,420)
const Presets = {"station":"Перрон","empty":"Без перчатки","valley":"За окном","lev":"Лев","canopy":"Навес","window":"Окно"}
const Frame = '<svg xmlns="http://www.w3.org/2000/svg" width="1200" height="420" viewBox="0 0 1200 420">'
const SKY = """<defs>
<linearGradient id="sky" x2="0" y2="1">
<stop stop-color="#424878"/><stop offset=".23" stop-color="#a37790"/><stop offset=".46" stop-color="#fbb28a"/><stop offset=".62" stop-color="#ffe4a8"/><stop offset="1" stop-color="#c08c85"/></linearGradient>
<radialGradient id="sun"><stop stop-color="#fffad5"/><stop offset=".32" stop-color="#ffce88" stop-opacity=".85"/><stop offset="1" stop-color="#ff9867" stop-opacity="0"/></radialGradient>
<linearGradient id="platform" x2=".2" y2="1"><stop stop-color="#b47e79"/><stop offset="1" stop-color="#302e47"/></linearGradient>
<linearGradient id="water" x2="0" y2="1"><stop stop-color="#ffce98"/><stop offset="1" stop-color="#685474"/></linearGradient>
</defs>
<path fill="url(#sky)" d="M0 0H1200V420H0Z"/>
<circle cx="804" cy="205" r="278" fill="url(#sun)"/>
<circle cx="804" cy="205" r="34" fill="#fff9cd"/>
<path fill="#fabcad" opacity=".48" d="M260 84l71-4 40-6 145-4 62 3 98 1-76 6-108 1-41 4z M695 116l108-10 110 3 109 1-138 5z M10 175l240-22 150 3-149 10z"/>
<path fill="#fcaaa1" opacity=".5" d="M724 32l93-4 66-10 84-3 72-15h161v31l-120-7-100 7z"/>
<path fill="#815e80" opacity=".55" d="M0 0h490l-80 17-64 4-77 26-101 3-80 11H0Z M1020 131l70-19 110-5v31z"/>
<g transform="translate(165,-24)" fill="none" stroke="#573e57" stroke-width="1.7"><path d="M690 115q6-3 10 3 4-7 12-6M715 106q5-2 7 2 3-5 8-4M661 110q3-2 6 2 3-4 6-3"/></g>"""
const Station = """<g fill="#4a405b">
<path d="M563 250V156h5l12-48 12 48h4v94H563M580 120V91h2v29M612 250v-71h6l6-31 6 31h5v71z"/>
<path d="M515 255v-45l22-22h77l25 23v44z"/></g>
<circle fill="#ffc28e" cx="580" cy="171" r="7"/>
<path stroke="#45334c" stroke-width="2" d="M580 165v6l4 2"/>
<path stroke="#54425c" fill="none" stroke-width="2" d="M0 97Q299 212 511 132Q805 191 1032 108L1200 143 M0 110Q299 231 511 140Q788 206 1032 120L1200 161"/>
<path fill="#463954" d="M507 296V119h6v177M486 133v-4h52v4M1027 290V90h8v200M1006 110v-5h55v5"/>
<path fill="#483a54" d="M0 259H1200V320H0Z"/><path fill="#d68878" d="M0 268H1200V272H0Z M0 291H1200V294H0Z"/>
<path fill="#28273e" d="M0 277H1200V284H0Z M0 297H1200V309H0Z"/>
<path fill="url(#platform)" d="M0 308H1200V420H0Z"/>
<path fill="#ffc895" d="M0 308H1200V312H0Z M0 319H1200V321H0Z"/>
<path stroke="#282443" stroke-width="1.5" opacity=".6" d="M0 354H1200M0 402H1200M347 323L190 420M535 323L441 420M725 323L710 420M902 323L960 420M1080 323L1200 420"/>
<path fill="#f2a176" opacity=".5" d="M767 312h73l54 108H676z"/>
<path fill="#201e34" opacity=".65" d="M332 360h298l-143 43H21z M639 367h72l-88 53H440z"/>
<g fill="#29263a">
<path d="M359 277h9v87h-9zM603 277h9v87h-9z M343 327h285v9H343z M344 280h284v13H344z M344 296h284v12H344zM344 311h284v9H344z"/>
<path fill="#b46b56" d="M344 280h284v2H344zM344 296h284v2H344zM343 327h285v2H343z"/>
<path d="M350 321v-8h30v4h-25v14h-5z M620 321v-8h-30v4h25v14h5z"/></g>
<path stroke="#ffd19e" stroke-width="1.4" fill="#b34336" d="M519 327l2-4 9-1 6-4 5 1-3 3 10-1 4 6z"/>"""
const Canopy = """<path fill="#17192c" d="M0 0H735L226 64H0Z M0 75L616 0H0Z M80 0h47v420H80z M68 320h70v100H68z M62 377h81v43H62z M0 0h30v420H0Z"/>
<path stroke="#292335" stroke-width="9" d="M115 153L245 41M92 166L0 83M128 95L380 22 M188 87V44"/>
<path stroke="#d08964" stroke-width="3" d="M126 152V320 M131 81L625 18"/>
<path fill="none" stroke="#211f31" stroke-width="6" d="M310 17V92M265 31V66H351V19"/>
<circle fill="#171929" cx="309" cy="114" r="44"/><circle fill="#ffce92" cx="309" cy="114" r="36"/>
<circle fill="none" stroke="#694451" stroke-width="4" stroke-dasharray="2 14.76" cx="309" cy="114" r="32"/>
<path stroke="#292535" stroke-width="4" d="M335 120L309 114L317 129"/>
<circle fill="#292535" cx="309" cy="114" r="4"/>
<path fill="#18192d" d="M1087 420V112h10v308M1057 103l34-13 34 13v8h-68z M1088 97V79h7v18"/>
<path fill="#ffd491" stroke="#292335" stroke-width="5" d="M1064 111h54l-12 46h-30z"/>
<path fill="#1e1b31" d="M1067 158h50l-21 25h-9z M1078 312h27v108h-27z"/>
<path fill="#121524" d="M0 404h1200v16H0zM975 352h225v14H975z M987 360h10v60h-10z M1152 360h10v60h-10z"/>"""
const Lev = """<svg xmlns="http://www.w3.org/2000/svg" width="160" height="300" viewBox="0 0 160 300">
<path fill="#1b1b2b" d="M45 164l27 2 15 71-9 49 18 10H54l5-59z"/>
<path fill="#252137" d="M69 163h39l-2 65 6 55 21 9v5H87l-7-58z"/>
<path fill="#cf8067" d="M62 28h44l3 14 5 9-6 3-2 12-10 1-3 18-34-1z"/>
<path fill="#19192a" d="M50 30l-5-9 8 2-2-9 11 2L83 5l-1 6 22 1-4 5 15 8-6 7-11-3-7 12-8-4-1 12-12 20-15-6-6-19-7-4z"/>
<path fill="#efab7d" d="M82 11l22 1-4 5 15 8-17-6zM105 34l9 17-6 3-2 12-5-1 4-14z"/>
<path fill="#282338" d="M53 67l42 3 16 24 11 111-100 1 15-61 1-40z"/>
<path fill="#413349" d="M41 92l25-13 14 9-22 58-19 38-15 17 10-65z"/>
<path fill="#191b2e" d="M55 95l26-4 12 51 9-3-15 22-25-10zM98 97l22 68-15-12z"/>
<path fill="#bb4c3b" d="M47 61l32 5 22 1 3 17-27-4-25 5-11-13zM53 77L20 93 1 88l17 15 39-16z"/>
<path fill="#f4a16d" d="M75 66h27l2 18-4-3-2-10zM106 86l7 10 10 108-8-17z"/>
</svg>"""
const WINDOW = """<path fill="#191c30" fill-rule="evenodd" d="M0 0H1200V420H0Z M95 30h970q35 0 35 35v260q0 35-35 35H95q-35 0-35-35V65q0-35 35-35Z"/>
<path fill="#ffffff" opacity=".11" d="M160 30h95L70 315V176zM303 30h30L109 360H81zM880 30h100L765 360H660z"/>
<path stroke="#825463" stroke-width="8" fill="none" d="M95 25h970q40 0 40 40v260q0 40-40 40H95q-40 0-40-40V65q0-40 40-40Z"/>
<path fill="#252138" d="M366 0h32v375h-32zM0 377h1200v23H0z"/>
<path fill="#e69a72" d="M115 362h959v3H115zM0 376h1200v3H0zM366 30h3v333h-3z"/>
<path fill="#141728" d="M0 180Q200 143 207 246l22 174H0Z M1200 180q-200-37-207 66l-22 174h229z"/>
<path fill="#ffa36d" d="M0 180Q200 143 207 246l22 174-16-5-13-160Q188 152 0 180"/>
<path fill="#3c2a3c" d="M208 398L423 343H989L986 399Z"/>
<path fill="#171526" d="M282 382l734-6v44H282z"/>
<path fill="#efe1bd" d="M546 281h67l-9 77h-49z"/>
<path fill="#ab635b" d="M543 276h73v9h-73zM552 301h57l-3 32h-50z"/>
<path fill="#eaa372" d="M599 301h10l-3 32h-8z"/>"""

static func svg(id: String) -> String:
	if id == "lev":
		return Lev
	if id == "canopy" or id == "window":
		return Frame + (WINDOW if id == "window" else Canopy) + "</svg>"
	var result := Frame + SKY
	var rng := RandomNumberGenerator.new()
	rng.seed = 2241
	for i in 45:
		result += '<circle cx="%d" cy="%d" r=".7" fill="#ffead0" opacity=".48"/>' % [rng.randi_range(0,1200),rng.randi_range(0,88)]
	for i in 3:
		var color: String = ["#d3847c","#a66b78","#805878"][i]
		result += '<path fill="%s" opacity=".78" d="M0 420' % color
		for x in range(0,1210,15):
			var y := 202 + 19*i + 20*sin(x*0.008 + i*0.7) + 10*sin(x*0.022-i) + rng.randf_range(-4,4)
			result += 'L%d %d' % [x,y]
		result += 'V420Z"/>'
	if id in ["station","empty"]:
		for i in 2:
			var x := 0
			while x < 1200:
				var w := rng.randi_range(25,65)
				var y := rng.randi_range(193,230) + i*33
				var color := "#815673" if i == 0 else "#56425e"
				result += '<g transform="translate(%d,%d)"><path fill="%s" d="M0 80V0l10-12h6v-8h5v8h%dL%d 0V80Z"/>' % [x,y,color,w-30,w]
				for j in range(4,w-2,9):
					for k in range(5,258-y,12):
						if rng.randf() > .52:
							result += '<path fill="#ffc48b" opacity=".67" d="M%d %dh4v6h-4z"/>' % [j,k]
				result += '</g>'
				x += w + 1
		result += Station if id == "station" else Station.get_slice('<path stroke="#ffd19e"', 0)
	else:
		result += '<path fill="url(#water)" d="M0 251H1200V420H0Z"/>'
		for i in 170:
			result += '<path stroke="#ffe0a6" opacity=".58" d="M%d %dh%d"/>' % [rng.randfn(791,55), rng.randi_range(253,348),rng.randi_range(1,63)]
		result += '<path fill="#453e61" d="M0 234Q204 217 490 277L0 305Z M1200 260L953 278 1200 300Z"/>'
		for i in 84:
			var x := rng.randi_range(0,453)
			var y := 235 + x*x*0.000204
			var h := rng.randi_range(10,65)
			result += '<path fill="#453e61" d="M%d %dl10-%d 10 %dz"/>' % [x,y,h,h]
	return result + "</svg>"

static func raster(id: String) -> Image:
	var image := Image.new()
	if image.load_svg_from_string(svg(id)) != OK:
		return null
	return image
