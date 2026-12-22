extends RefCounted
## Ink shapes match the Dream 0 paper cast. Our bodies are redrawn, rather
## than stretching a neutral standing card into a chair or a kneeling pose.
static func path(d:String, c:String, edge:String="", w:=1.2)->String:
	return '<path d="%s" fill="%s" stroke="%s" stroke-width="%s" stroke-linejoin="round" stroke-linecap="round"/>'%[d,c,edge if edge!="" else "none",w]

static func head(female:bool, tone:String, pose:String, phase:bool)->String:
	var angle:=0.
	match pose:
		"sitting","holding","mourning":angle=9 if not phase else 16
		"camera","push","point":angle=-8 if not phase else -14
		"kneel":angle=19 if not phase else -7
	var out:='<g transform="rotate(%s 80 47)">'%angle
	out+=path("M72 38l17-1 2 13-8 6-12-7z","#35313b")
	out+=path("M71 14q8-8 19-3 11 4 10 14l-1 6 3 5-5 2-1 6-5 4-14-4-8-8-4-12z","#272831",tone,.95)
	if female:
		out+=path("M65 47q1-10-2-18-1-17 11-21 15-7 26 6l3 11-10-4-6-8q0 13-11 17l-3 11 2 13-7-2z","#191a22",tone,1.3)
		out+=path("M65 24q4-13 16-14-8 4-12 17l1 9-4-3z","#38323a")
	else:
		out+=path("M65 27q-2-12 5-17 9-9 17-5l4 3 7-1 5 8-1 7-8-2-8-7-4 6-11 4-2 12-5-3z","#1a1d26",tone)
	out+=path("M86 27q3-2 7 0l-2 1-5 1z","#a29d92")
	out+=path("M92 38l5-1-1 2-4 1z","#655a5e")
	return out+"</g>"

static func draw(which:String, female:bool, frame:int,coat:String,edge:String)->String:
	var phase:=frame!=0
	var seated:=which in ["sitting","point","camera_seated","drinking","slumped"]
	var bent:=which=="kneel"
	var direction:=-1 if which in ["point","push","drinking","offer","holding"] else 1
	var out:='<g transform="translate(160 0) scale(-1 1)">' if direction==-1 else "<g>"
	if which=="lying":
		return '<g transform="translate(198 -45) rotate(86)">'+draw("slumped",false,0,coat,edge)+'</g>'
	if seated:
		out+=path("M71 136l15 2q7 9 19 11l9 5-4 31 6 4-1 4-17-1-3-6 1-24-21-5-8-9z","#171820",edge)
		out+=path("M62 128q5 0 16 4l9 10q6 4 17 8l3 8-12 27-1 7 8 4-1 3-20-1-2-7 8-30-23-6q-9-4-10-11z","#1e2029",edge)
	elif bent:
		out+=path("M57 132l32-4 12 22 6 20q1 5-4 9l-25 9-9 8-25 1-3-4 8-5 17-9 16-10-6-14-14 18-23 4-12 9-15 1-1-5 9-11 24-7z","#21222a",edge)
	else:
		out+=path("M65 121l17-2-3 36-5 33 4 6-1 5-23 1-1-4 10-8 2-30zM80 119l17 4-1 31 6 33 12 6 1 5-23 1-5-11-5-33z","#181a22",edge)
	var shift:=31 if seated else (30 if bent else 0)
	var lean:=12. if which in ["slumped","kneel"] else (-8. if which=="push" else 0.)
	out+='<g transform="translate(0 %s) rotate(%s 80 120)">'%[shift,lean]
	out+=path("M66 45q9-5 17-3l13 3 9 14-6 28 3 23 4 18q-17 9-43 4l-9-4 4-21 2-19-7-21 5-17z",coat,edge,1.5)
	out+=path("M61 49l11-3 8 10 10-12 11 6-9 11-8-3-4 44-4-38-8 2z","#48404a")
	out+=path("M63 91l14 7-2 3-13-5zM86 113l13 3 3 8-4-4-13-4z","#39353e")
	# Far upper arm and sleeve folds.
	var outer:="M62 48q-8 1-11 16l-4 28 7 21 9-4-4-19 9-27z"
	if which in ["sitting","point","slumped","drinking","kneel"]:outer="M61 49q-8 1-11 13l-4 24q0 7 5 12l18 13 7-7-17-16 10-27z"
	if which in ["holding","camera","embrace"]:outer="M60 48q-10 6-11 23l-2 15q0 9 9 11l27-10 1-9-23 5 8-21z"
	out+=path(outer,coat,edge)
	var sleeve:=""
	var hand:=""
	match which:
		"push","offer":
			sleeve="M94 48q10-2 16 10l7 11 22-3 2 10-26 7q-5 0-9-4l-16-17z" if not phase else "M94 48q10-2 16 7l12 6 22-8 5 8-26 14-11-1-20-11z"
			hand="M138 66l6-3 6-5 3 1-3 5 7-2-1 5-9 6-6 3z" if not phase else "M144 53l6-3 5-5 2 1-2 5 4-1-1 5-8 6z"
		"camera":
			sleeve="M94 47q9-2 13 7l9 20q3 8-4 11l-9-3-9-34z"
			hand="M107 79l-8-20-6-13 6-5 7 11 9 20-2 9z"
		"holding","embrace":
			sleeve="M95 48q11-2 15 12l4 14-3 10-21 11-6-9 17-12-9-14z" if not phase else "M95 48q12-1 15 11l5 15-3 7-22 8-4-8 17-11-10-13z"
			hand="M84 84l8-4 4 7-9 7-9-2 2-5z"
		"drinking":
			sleeve="M95 49q9 2 9 12l4 16 11-17 8 6-12 26q-9 10-14-2l-11-23z" if not phase else "M94 47q8-1 13 10l10 9-14-21 6-6 18 22q3 7-2 15l-7 4-19-13z"
			hand="M118 61l2-9 6-1 3 7-4 9z" if not phase else "M103 45l-7-8 1-6 5-1 8 9z"
		"point":
			sleeve="M92 49q14 0 17 15l5 12 16-1 2 9-23 5-8-9-12-17z" if not phase else "M92 49q14 0 19 15l4 6 18-8 5 8-25 13-6-3-17-16z"
			hand="M130 74l14-2 5 2-9 3 2 3-9 6z" if not phase else "M133 63l15-7 2 2-8 6 2 2-9 8z"
		"slumped","kneel":
			sleeve="M95 49q11 1 12 12l6 24-17 21-9-5 12-21-10-18z" if not phase else "M94 48q9 0 14 11l9 17-12 10-12-11-7-10 7-5 13 10-14-14z"
			hand="M87 100l7 4-7 9-9-1-2-3z" if not phase else "M87 67l-8-8-1-6 5-1 10 10z"
		_:
			sleeve="M94 47q11 1 15 15l5 22-7 24-10-2 5-22-11-19z"
			hand="M97 105l10 1-2 10-4 6-4-2-1-7z"
	out+=path(sleeve,coat,edge,1.2)+path(hand,"#39343b",edge,.75)
	out+=head(female,edge,which,phase)
	return out+"</g></g>"


# These poses retain the grain, edge and human proportions of the game's
# illustrated silhouettes. Funeral coats are mostly matte and catch a
# short, cold thread of light, not the white cutline of a cardboard stand.
static func funeral_guest(idx:int, female:bool)->String:
	var pose:=idx%6
	var tint:String=["#292c35","#32313a","#262a30","#30353a","#282c31","#2f2f37"][idx%6]
	var edge:String=["#686d77","#676b76","#78767a","#5d6970","#6d7379","#707079"][idx%6]
	var cloth:=path("M60 144l15-2 3 18-6 28 4 7-1 3-24 1 1-5 10-8 1-23zM78 145l18 1-1 29 4 14 11 6v3l-20 1-7-11z","#1b1e25",edge)
	var sway:=float([6,-4,3,8,-7,2][pose])
	cloth+='<g transform="rotate(%s 79 103)">'%sway
	var coat:="M63 44q13-7 27 1l13 6 6 13-4 27 3 23 6 40q-25 11-60 2l-4-4 8-42 1-24-6-16 4-20z"
	if pose%3==2:coat="M59 45q15-12 34-3l16 13-7 39 11 56-18 9-31-1-16-8 9-44 1-27-9-11z"
	cloth+=path(coat,tint,edge)
	cloth+=path("M64 47l9-3 7 13 11-11 9 4-15 17-3-4-5 58 1-59z","#41434a")
	cloth+=path("M63 113l12 5-1 3-13-3zM87 124l12-6 3 2-13 9z","#3c3d45")
	cloth+=head(female,edge,"mourning",pose%2==0)
	if pose in [0,3]:
		cloth+=path("M62 28q1-19 15-22 12-3 22 7l5 14-7-6-8-9-9 8-11 12 5 15-5 12-15-5 5-17z","#22232c",edge)
		cloth+=path("M59 48l11 5 12 8 13-9 4 2-10 11-13 2-17-12z","#4c4650")
	elif pose==1:cloth+=path("M63 21q2-16 12-18 13-5 23 6l3 8-4 4-13-3-12 7-9 2z","#282a31",edge)
	if pose in [0,2]:
		cloth+=path("M96 50q10 1 13 13l1 18-7 10-12-2-10-27 5-8 8 8 4 12-4-12z",tint,edge)
		cloth+=path("M81 62l-4-9 2-12 4-3 3 3 2 9 3 9-3 5z","#43414a",edge)
		cloth+=path("M62 52q-10 8-12 27l-2 17 5 6 32-8 3-8-7-2-19 4 6-20z",tint,edge)
	elif pose==4:
		cloth+=path("M94 50l12 7 8 19-2 12-24 18-8-7 18-19-8-10z",tint,edge)
		cloth+=path("M79 99l9 4-4 8-13 3-2-4z","#41404a",edge)
		cloth+=path("M73 107l3 0-3 28-1 1z","#78786d")
		cloth+=path("M67 105q2-5 6-2 1-5 4-2 5 0 3 5l-5 4z","#765358")
	else:
		cloth+=path("M58 51q-10 7-10 24l-2 13 6 8 23 8 5-6-19-13 7-23zM97 52l11 9 4 23-3 13-22 9-5-8 16-12-7-19z",tint,edge)
		cloth+=path("M72 96l8 2 9-1 3 4-8 5-10-4z","#494750",edge)
	return cloth+"</g>"

static func grieving_son(frame:int, coat:String,edge:String)->String:
	var raised:=frame>0
	var out:=path("M64 141q12-4 26 2l12 13 13 14 7 11-3 7-17 7-16 3-5-3 4-4 14-7-16-12-16-10z","#252934",edge)
	out+=path("M61 137l26 9 6 13-8 16-13 11-12 2-18 0-9 5-18 1-3-5 6-6 24-6 9-14 8-15z","#1e222b",edge)
	out+=path("M64 148l10 7-10 17-8 6-13 2 10-6z","#383c47")
	out+=path("M70 81q16-7 29 6l8 19-3 21 5 20-11 10-15 1-28-11 7-16 3-14-9-17z",coat,edge,1.6)
	out+=path("M71 86l12 2 4 9 10-8 5 6-13 16-6-9-12-6z","#4d4a51")
	out+='<g transform="translate(-5 45) rotate(%s 82 42)">'%(-27 if raised else 22)
	out+=head(false,edge,"standing",false)+"</g>"
	if raised:
		out+=path("M95 90q10 3 13 13l3 17-4 6-24 8-7-6 19-12-6-15zM65 95q-10 4-12 18l-5 10-15-3-4 6 21 9 8-3 11-19z",coat,edge)
		out+=path("M32 120l-8-5-5-2-1 2 4 5-7-2 1 3 10 7 6-1zM80 128l-8 1-5 4 2 2 11-2 3-3z","#46444b",edge)
	else:
		out+=path("M97 93q10 5 10 17l-2 17-17 20-7-6 14-21-5-15zM64 94q-10 8-11 21l1 13 11 13 8-6-8-14 7-15z",coat,edge)
		out+=path("M80 141l6 3-5 7-10 4-3-1 1-4zM67 138l7-5 6 6-4 5-7 0z","#41414b",edge)
	return out
