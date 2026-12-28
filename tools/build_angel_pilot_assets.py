#!/usr/bin/env python3
"""Build only Angelessa's registered high-resolution pigment and surface form.

No source PNG is modified. Technical copies keep the game's logical canvas,
crop positions and pivots, but use the detail present before the prior half-size
resample. Shape maps are authored measurements/analytic forms, not light baked
into the color. Run with the same authorized sources as build_angel_supplied.
"""
from pathlib import Path
import argparse
import hashlib
import json
import re
import numpy as np
from PIL import Image, ImageFilter

import build_angel_supplied as base


ROOT = base.ROOT
OUT = ROOT / 'assets/characters/angelessa_pilot'
POSES = {
    # face center, ribcage center, outer wing midlines; logical canvas positions
    'provided': ((307,213),(323,426),(135,375),(530,398)),
    'crossed': ((312,233),(329,408),(142,415),(536,421)),
    'thinking': ((333,233),(356,454),(154,429),(548,411)),
    'hair_touch': ((326,244),(340,443),(154,430),(563,415)),
    'opening': ((321,156),(317,324),(144,310),(479,307)),
    'cheek': ((312,187),(324,350),(152,307),(475,289)),
}


def resource(path):
    return 'res://' + path.relative_to(ROOT).as_posix()


def blur(im, sigma):
    return np.asarray(Image.fromarray(np.uint8(np.clip(im, 0, 1)*255)).filter(
        ImageFilter.GaussianBlur(sigma)), dtype=np.float32) / 255.0


def smooth(a, b, x):
    t = np.clip((x-a)/(b-a), 0., 1.)
    return t*t*(3.-2.*t)


def form(pose, comp, owner, order):
    """Continuous integrable relief. No normal bevel around any cut layer."""
    rgba = np.asarray(comp, dtype=np.float32) / 255.
    r, g, b, alpha = rgba.transpose(2, 0, 1)
    y, x = np.indices(alpha.shape, dtype=np.float32) / 2.0
    face, ribs, wl, wr = POSES[pose]
    sitting = pose in ('opening', 'cheek')
    def form_at(at, rx, ry, depth, lean=0.):
        dx = (x-at[0] - lean*(y-at[1]))/rx
        dy = (y-at[1])/ry
        return depth*np.exp(-.5*(dx*dx + dy*dy))
    # Broad skin and blindfold use the same head volume. Subtle cheek and
    # bridge lift describe the 3/4 drawing, not the dark outlines or lips.
    height = form_at(face, 53 if sitting else 79, 58 if sitting else 77, 29 if sitting else 36, -.10)
    height += form_at((face[0]-21,face[1]+20),44,34,8.,-.18)
    height += form_at((face[0]-12,face[1]+6),15,21,4.0)
    # Ribcage, shoulders, sash and dress receive connected volume rather than
    # the discontinuous silhouette of each separate trimmed piece.
    height += form_at(ribs, 83 if sitting else 114, 100 if sitting else 151, 51 if sitting else 63, .05)
    height += form_at((ribs[0]-71,ribs[1]-28),43,58,14)
    height += form_at((ribs[0]+74,ribs[1]-26),44,61,13)
    height += form_at((ribs[0]+12,550 if sitting else 883),112,203 if sitting else 285,50 if sitting else 71,.07)
    if sitting:
        height += form_at((326 if pose=='opening' else 370,520 if pose=='opening' else 582),75,85,31.,-.24)
    else:
        height += form_at((164,1105),37,215,22.,.018)
    # Distinct primary flight-feather curvature. Gates use softly extended
    # material ownership, not the hard alpha boundaries of either wing.
    wing_ids = [order.index(k)+1 for k in ('wing_l','wing_r')]
    wing_relief = np.zeros_like(height)
    for idx, mid, sign in ((wing_ids[0],wl,-1),(wing_ids[1],wr,1)):
        mask = owner == idx
        envelope = blur(mask*(alpha > .75), 33.)
        envelope = smooth(.035,.48,envelope)
        wing = form_at(mid,61 if sitting else 75,164 if sitting else 233,45.,sign*.18)
        wing += form_at((mid[0]-sign*24,mid[1]+123),37,124,11.,sign*.095)
        contribution = wing*envelope
        height += contribution
        wing_relief += contribution
    skin = smooth(.035,.135,r-g)*smooth(.46,.79,r)*smooth(.2,.82,alpha)
    luma = .26*r+.63*g+.11*b
    # Decoupled microstructure from existing wide pigment shapes: no Sobel
    # on black lines, no sharpen pass, no cut border masquerading as height.
    keep = alpha*smooth(.10,.47,luma)
    low = blur(luma*keep, 13.) / np.maximum(.09, blur(keep,13.))
    wide = blur(luma*keep, 42.) / np.maximum(.09, blur(keep,42.))
    relief_detail = (low-wide) * (1.-blur(skin,17.)*.80)
    height += 11.*relief_detail*smooth(.46,.96,blur(alpha,22.))
    dy, dx = np.gradient(height*2.)
    # The feather envelope is a separate surface; differentiating its
    # blurred ownership edge creates a false raised ribbon on the blonde
    # lock in front of it. Keep all existing feather slopes, and remove
    # only the feather contribution from the actual foreground hair.
    hair_ids = [order.index(k)+1 for k in ('hair','hair_back') if k in order]
    hair_pixels = np.isin(owner,hair_ids)
    wy, wx = np.gradient(wing_relief*2.)
    dy[hair_pixels] -= wy[hair_pixels]
    dx[hair_pixels] -= wx[hair_pixels]
    grad = np.stack((-dx,-dy),2)
    extent = np.linalg.norm(grad,axis=2)
    grad *= np.minimum(1.,.61/np.maximum(extent,.001))[...,None]
    xyz = np.dstack((grad,np.ones(alpha.shape,np.float32)))
    xyz /= np.linalg.norm(xyz,axis=2)[...,None]
    return Image.fromarray(np.uint8(np.rint((xyz*.5+.5)*255)))


def seated(pose, sources):
    dirname = base.SEATED/'authored_v3'
    source_name = base.SEATED_INPUTS[pose][0]
    provenance = json.loads((dirname/'source_provenance.json').read_text())[pose]
    source = sources/source_name
    assert hashlib.sha256(source.read_bytes()).hexdigest() == provenance['files_sha256'][source_name]
    sx, sy, tx, ty = provenance['original_to_canvas']
    old = dirname/pose
    order = base.SEATED_ORDER[pose]
    low_size = (592,1032)
    size = tuple(i*2 for i in low_size)
    # The previously checked affine transform, sampled directly from the
    # full source at double target density, not resampling its 1x proxy.
    mapping = (1/(2*sx),0,-tx/sx,0,1/(2*sy),-ty/sy)
    full_src = Image.open(source).convert('RGBA')
    aligned = np.asarray(full_src.transform(size, Image.Transform.AFFINE,
        mapping, Image.Resampling.BICUBIC)).copy()
    aligned[aligned[...,3] < 16] = 0
    old_layers = {k:Image.open(old/f'{k}.png').convert('RGBA') for k in order}
    _, low_owner = base.layer_stack(order, old_layers)
    solid = low_owner.copy()
    # Find narrow subpixel fringe ownership at full resolution; use nearest
    # ownership for visible original pixels so no pixel is invented at seams.
    for i,k in enumerate(order,1):
        alpha_low = np.asarray(old_layers[k].getchannel('A'))
        low_owner[(low_owner==0)&(alpha_low>0)]=i
    for radius in (3,7,13):
        for i,k in enumerate(order,1):
            band = np.asarray(old_layers[k].getchannel('A').filter(ImageFilter.MaxFilter(radius)))>80
            low_owner[(low_owner==0)&band]=i
    owner = np.asarray(Image.fromarray(low_owner).resize(size,Image.Resampling.NEAREST)).copy()
    owner[(owner==0)&(aligned[...,3]>0)]=order.index('torso')+1
    # Old ownership masks clip through a handful of the outline pixels
    # of the dress/hair. Those black pixels visibly travel on the rotating
    # wing despite the feather donor and the neutral cel being clean.
    # Transfer ONLY foreground ink immediately adjacent to its nearest
    # non-wing owner, with support from the exact authored wing PNG.
    foreground=np.where(owner>2,owner,0).astype(np.uint8)
    nearest=foreground.copy()
    for _ in range(10):
        old_near=nearest.copy()
        for dy,dx in ((0,-1),(0,1),(-1,0),(1,0),(-1,-1),(-1,1),(1,-1),(1,1)):
            candidate=np.roll(old_near,(dy,dx),(0,1))
            fill=(nearest==0)&(candidate>2)
            nearest[fill]=candidate[fill]
    source_wing=sources/base.SEATED_INPUTS[pose][1]['wing_l']
    assert hashlib.sha256(source_wing.read_bytes()).hexdigest()==provenance['files_sha256'][source_wing.name]
    wing_donor=np.asarray(Image.open(source_wing).convert('RGBA').transform(size,Image.Transform.AFFINE,
        mapping,Image.Resampling.BICUBIC)).astype(np.int16)
    pigment=aligned.astype(np.int16)
    lum=pigment[...,:3].mean(2)
    donor_lum=wing_donor[...,:3].mean(2)
    wrong_ink=(owner>0)&(owner<=2)&(nearest>2)&(pigment[...,3]>170)&(wing_donor[...,3]>170)
    wrong_ink&=(donor_lum-lum>40)&((pigment[...,0]-pigment[...,2]>-12)|(lum<100))
    wrong_ink&=lum<150
    print(pose, "registered foreign outline pixels transferred", int(wrong_ink.sum()),flush=True)
    owner[wrong_ink]=nearest[wrong_ink]
    # Match the original visible pigment to the independently supplied cutout
    # at the two moving hair/feather/sleeve contacts. The old hand-cut masks
    # put a ribbon of blond/brown hair on the sleeve and wing: when those
    # rotate independently it prints blue pinholes inside the hair. Change
    # only ownership where the actual original RGB matches its donor much
    # better, never the aligned original color or alpha.
    donor_images={}
    for name in set(base.SEATED_INPUTS[pose][1].values()):
        src=sources/name
        assert hashlib.sha256(src.read_bytes()).hexdigest()==provenance['files_sha256'][name]
        donor_images[name]=np.asarray(Image.open(src).convert('RGBA').transform(size,Image.Transform.AFFINE,
            mapping,Image.Resampling.BICUBIC))
    donors={k:donor_images[base.SEATED_INPUTS[pose][1][k]] for k in order}
    def neighborhood_of(mask, steps):
        region=mask.copy()
        for axis in (0,1):
            for step in steps:
                region |= np.roll(region,step,axis)|np.roll(region,-step,axis)
        return region
    def donor_distance(k):
        d=donors[k]
        error=np.mean(np.abs(d[...,:3].astype(np.int16)-pigment[...,:3]),axis=2,dtype=np.float32)
        error[d[...,3]<170]=255.
        return error
    initial=owner.copy()
    yy,xx=np.ogrid[:size[1],:size[0]]
    contact=((xx<530)|(xx>780))&(yy>360)&(yy<1380)&(aligned[...,3]==255)&(initial>0)
    initial_distance=np.full(initial.shape,255.,np.float32)
    for i,k in enumerate(order,1):
        dist=donor_distance(k)
        initial_distance[initial==i]=dist[initial==i]
    # An authored feather and blue cloth may have almost identical RGB,
    # so do not swap their painted edge on color similarity alone. The
    # marked hair strip is a stronger case: it matches the supplied hair
    # donor and not the sleeve or feather currently carrying it.
    i=order.index('hair_back')+1
    dist=donor_distance('hair_back')
    near=neighborhood_of(initial==i,(1,2,4,8,16))
    warm=pigment[...,0]-pigment[...,2]>14
    matching=contact & near & (initial!=i) & (dist<17.) & (dist+15.<initial_distance) & warm
    # Closing one/two-pixel sampling gaps preserves the connected seam,
    # but still requires the source/donor match on the added pixels.
    joined=np.asarray(Image.fromarray(np.uint8(matching)*255).filter(
        ImageFilter.MaxFilter(5)).filter(ImageFilter.MinFilter(5)))>0
    matching |= joined & contact & near & (initial!=i) & (dist<23.) & (dist+9.<initial_distance) & warm
    owner[matching]=i
    if pose=='opening':
        # The opening's upper-left lock meets the collar. The old
        # rectangular mask left a strip of actual blond hair entirely on
        # torso, although its torso donor is transparent at these points.
        # Move that exact pigment to its supplied, independently moving
        # hair cel; this closes the vertical frame-87 split.
        curl_contact=(xx>475)&(xx<555)&(yy>350)&(yy<505)&(aligned[...,3]==255)
        curl_ink=curl_contact&(owner==order.index('torso')+1)&(dist<26.)
        curl_ink&=(donors['hair_back'][...,3]>150)&(donors['torso'][...,3]<90)
        owner[curl_ink]=i
        print(pose, "authored upper curl recovered from torso",int(curl_ink.sum()),flush=True)
        # The lower curled lock and dress outline meet again below the arm.
        # The old cut had a disconnected strip of skirt ink on the hair
        # bone and a reciprocal black hair tip carried by its wing. Match
        # the distinct real cutouts here, including the dark hair contour.
        lower=(xx>270)&(xx<500)&(yy>850)&(yy<1300)&(aligned[...,3]==255)
        exact_tip=lower&(owner!=i)&(dist<12.)&(dist+35.<initial_distance)&warm
        owner[exact_tip]=i
        hair_cover=np.asarray(Image.fromarray(donors['hair_back'][...,3]).filter(ImageFilter.MaxFilter(9)))>30
        foreign=lower&(owner==i)&(~hair_cover)
        wing=order.index('wing_l')+1
        lap=order.index('lap')+1
        torso=order.index('torso')+1
        # Left skirt's edge is in its authored torso/lap scan. The lap is
        # the planted carrier in this region; its opaque edge is only
        # a few high-resolution samples wide. Do not send it to the wing
        # (otherwise the black line drifts as the feathers move).
        dress_cover=np.asarray(Image.fromarray(donors['lap'][...,3]).filter(ImageFilter.MaxFilter(7)))>40
        wing_cover=np.asarray(Image.fromarray(donors['wing_l'][...,3]).filter(ImageFilter.MaxFilter(5)))>40
        dress=foreign&dress_cover
        owner[dress&(yy>=900)]=lap
        owner[dress&(yy<900)]=torso
        owner[foreign&(~dress_cover)&wing_cover]=wing
        print(pose, "disconnected lower contact recollected", int(exact_tip.sum()), int((foreign&(dress_cover|wing_cover)).sum()),flush=True)
    # The seated opening's right wing also carried a few torso/sleeve
    # pixels. Only remove foreign pigment whose exact authored donor
    # agrees, and never move otherwise valid feather pixels onto skin.
    if pose=='opening':
        best_distance=initial_distance.copy()
        for i,k in enumerate(order,1):
            if k not in ('torso','arm_left','arm_right'):
                continue
            dist=donor_distance(k)
            near=neighborhood_of(initial==i,(1,2,4,8))
            matching=contact & near & (initial<=2) & (owner==initial) & (dist<8.) & (dist+35.<initial_distance)
            matching &= dist<best_distance
            owner[matching]=i
            best_distance[matching]=dist[matching]
    # Cheek pose: the actual stand-alone right arm contains the shoulder
    # cap and its outer black outline, but the old topology gave the same
    # outline to the independently breathing torso. Keeping the shoulder
    # cap together on the arm's pinned carrier closes the white split.
    sleeve_edge=np.zeros(initial.shape,bool)
    if pose=='cheek':
        arm_id=order.index('arm_right')+1
        torso_id=order.index('torso')+1
        arm_alpha=donors['arm_right'][...,3]
        sleeve_region=(xx>810)&(yy>350)&(yy<930)&(aligned[...,3]==255)
        rim=np.asarray(Image.fromarray(arm_alpha).filter(ImageFilter.MinFilter(19)))<120
        arm_support=np.asarray(Image.fromarray(arm_alpha).filter(ImageFilter.MaxFilter(9)))>40
        sleeve_edge=sleeve_region & arm_support & rim
        arm_dist=donor_distance('arm_right')
        same_cap=sleeve_region & (owner==torso_id)&(((arm_alpha>170)&(arm_dist<20.)) | sleeve_edge)
        same_cap&=neighborhood_of(initial==arm_id,(1,3,7,13,16))
        owner[same_cap]=arm_id
        print(pose, "authored shoulder cap reunited with arm",int(same_cap.sum()),flush=True)
        # Right front lock is part of the head cel, unlike the long left
        # back lock. Its lower edge was clipped into the torso mask. The
        # independently supplied hair cutout proves these pixels are hair;
        # carry them on the head's affine instead of the breathing chest.
        head_id=order.index('head')+1
        right_lock=(xx>670)&(xx<870)&(yy>265)&(yy<700)&(aligned[...,3]==255)
        front_match=donor_distance('hair_back')
        # Include the cream highlights as well as dark and warm strands.
        # A chroma-only test strands pale highlights on the moving torso.
        head_near=neighborhood_of(initial==head_id,(1,3,7,13,16))
        hair_alpha=donors['hair_back'][...,3]
        front_lock=right_lock&(owner!=head_id)&(front_match<25.)&(hair_alpha>170)&head_near
        reviewed=np.asarray(Image.fromarray(np.uint8(front_lock | (owner==head_id))*255).filter(
            ImageFilter.MaxFilter(5)).filter(ImageFilter.MinFilter(5)))>0
        front_lock|=reviewed & right_lock & (owner!=head_id)&(front_match<36.)&(hair_alpha>170)&head_near
        owner[front_lock]=head_id
        print(pose, "authored right-front lock reunited with head",int(front_lock.sum()),flush=True)
        # The cheek rests on the raised hand. The previous cut left a strip
        # of its actual palm/face paint on the independent torso, so a thin
        # dark open line appears through the hand when the head breathes.
        # The supplied arm exists at the same registration as the hand and
        # the hand is already pinned to the head; place the contact strip
        # on that carrier, not the breathing chest.
        hand_id=order.index('arm_left')+1
        hand_contact=(xx>470)&(xx<665)&(yy>350)&(yy<525)&(aligned[...,3]==255)
        hand_near=neighborhood_of(initial==hand_id,(1,3,7,13,16))
        hand_dist=donor_distance('arm_left')
        hand_support=donors['arm_left'][...,3]>150
        misplaced=hand_contact&(owner==torso_id)&hand_near&hand_support
        palm=misplaced&(hand_dist<28.)
        # Dark hair/face outline crossing the hand belongs to head rather
        # than palm; its separately authored hair cutout confirms it.
        line=misplaced&(front_match<35.)&(donors['hair_back'][...,3]>100)&(pigment[...,:3].max(2)<130)
        owner[palm]=hand_id
        owner[line]=head_id
        # The supplied torso has no paint in the remaining disputed palm
        # contact strip; all these opaque original samples are supported
        # by the real arm donor, even its dark antialiased boundary.
        carrier=misplaced&(owner==torso_id)&(donors['torso'][...,3]<75)&(donors['arm_left'][...,3]>150)
        owner[carrier]=hand_id
        # A few antialiased middle samples match both adjacent donors less
        # precisely. The contour is a continuous strip, so close tiny
        # classification islands only where actual arm support exists.
        join=np.asarray(Image.fromarray(np.uint8((owner==hand_id)|(owner==head_id))*255).filter(
            ImageFilter.MaxFilter(7)).filter(ImageFilter.MinFilter(7)))>0
        owner[misplaced&join&(owner==torso_id)&(hand_dist<48.)]=hand_id
        print(pose, "authored cheek/palm contact reunited",int((misplaced&(owner!=torso_id)).sum()),flush=True)
    transfers=(owner!=initial)
    print(pose, "donor-confirmed moving contact pixels transferred", int(transfers.sum()),flush=True)
    for i,k in enumerate(order,1):
        affected=int((transfers&(owner==i)).sum())
        if affected:
            print("  corrected owner",k,affected,flush=True)
    solid_up = np.asarray(Image.fromarray(solid).resize(size,Image.Resampling.NEAREST))
    parts={}
    for i,k in enumerate(order,1):
        part = np.zeros_like(aligned)
        is_front = owner == i
        part[is_front] = aligned[is_front]
        low = np.asarray(old_layers[k].resize(size,Image.Resampling.BICUBIC))
        # Historical off-cut RGB stays hidden; it merely supports the
        # original moving contact. All visible rest paint remains the scan.
        under = (owner>i)&(solid_up>i)&(aligned[...,3]==255)&(low[...,3]>38)
        part[under]=low[under]
        # Extend only with actual authored, registered layer paint under
        # opaque higher-order source pixels. The standalone wing and hair
        # drawings contain continuous detail behind the adjoining sleeve;
        # copying their nearest edge would create a striped fake feather.
        donor=donors[k]
        owned=(is_front)&(aligned[...,3]>110)
        # Real donor underlap, not the previous nearest/borrowed ink. Keep a
        # slightly wider hidden margin on examined moving contacts.
        neighborhood=neighborhood_of(owned,(1,3,7,13))
        if k in ('wing_l','wing_r','hair_back','torso','arm_left','arm_right'):
            wider=neighborhood_of(owned,(1,3,7,13,16))
            neighborhood |= wider & contact
        hidden=(owner>i)&(aligned[...,3]==255)&neighborhood&(donor[...,3]>96)
        part[hidden]=donor[hidden]
        if pose=='cheek' and k=='torso':
            # Do not keep a *second* hidden shoulder outline on the torso;
            # its real material interior stays underlapped under the arm.
            arm_id=order.index('arm_right')+1
            part[sleeve_edge&(owner==arm_id)]=0
            # The right front lock also needs hidden paint beneath its
            # moving head cel at the shoulder join. The same exact original
            # warm hair fills only where the opaque head hides it at rest.
            head_id=order.index('head')+1
            near_torso=neighborhood_of(np.isin(owner,[order.index(n)+1 for n in ('torso','arm_right')]),(1,3,7,13,16))
            front_overlap=(owner==head_id)&right_lock&near_torso&(front_match<24.)&warm
            part[front_overlap]=aligned[front_overlap]
            print(pose, "authored front-lock overlap on torso",int(front_overlap.sum()),flush=True)
        if pose=='cheek' and k=='arm_left':
            # Real hidden palm pixels under the opaque face close
            # interpolation cracks at the pinned cheek joint.
            head_id=order.index('head')+1
            near_hand=neighborhood_of(owner==order.index('arm_left')+1,(1,3,7,13,16))
            arm_id=order.index('arm_left')+1
            palm_under=(owner>arm_id)&hand_contact&near_hand&(donor[...,3]>96)
            part[palm_under]=donor[palm_under]
            # Head and hand contact transforms are nearly coincident;
            # keeping the original hidden outline on the arm also covers
            # the subpixel cut edge of the independently moving hair.
            same_contact=(owner>arm_id)&hand_contact&near_hand&(aligned[...,3]==255)
            same_contact&=(donors['arm_left'][...,3]>120)|(donors['hair_back'][...,3]>120)
            part[same_contact]=aligned[same_contact]
            print(pose, "authored hidden palm support",int(palm_under.sum()),flush=True)
        if pose=='cheek' and k=='torso':
            # The neckline moves a fraction separately from the torso.
            # Only the source-visible opaque neck paint at this join is
            # duplicated beneath its own layer; never fill air outside.
            neck_id=order.index('neckline')+1
            near_torso=neighborhood_of(owner==order.index('torso')+1,(1,3,7,13))
            neck_support=(owner==neck_id)&(aligned[...,3]==255)&near_torso
            neck_support&=(xx>620)&(xx<725)&(yy>500)&(yy<650)
            part[neck_support]=aligned[neck_support]
        if pose=='cheek' and k in ('torso','lap'):
            # On the other side the raised arm and the lap hold the long
            # lock against different carriers. Supply only original hair
            # pigment under the relevant opaque foreground, close to the
            # join. This is hidden at rest and covers a moving pinhole.
            hair_id=order.index('hair_back')+1
            contact_ids=[order.index(n)+1 for n in ('arm_left','torso') if k=='torso'] if k=='torso' else [order.index('lap')+1]
            near_contact=neighborhood_of(np.isin(owner,contact_ids),(1,3,7,13,16))
            support=(owner==hair_id)&(aligned[...,3]==255)&near_contact&(donor_distance('hair_back')<24.)
            support&=(xx>220)&(xx<480)&(pigment[...,0]-pigment[...,2]>7)
            support&=((yy>380)&(yy<870)) if k=='torso' else ((yy>=870)&(yy<1300))
            part[support]=aligned[support]
            print(pose, "authored hair overlap on "+k,int(support.sum()),flush=True)
        if pose=='opening' and k=='torso':
            # Opening sleeves are both welded to this torso affine. The
            # independent hair swing can otherwise expose the wing between
            # the inner lock and that fixed sleeve. A narrow, real duplicate
            # of the fully opaque original hair's inner contact is hidden
            # below its moving foreground cel; the exact donor confirms
            # the pigment. This support moves with the fixed sleeve edge,
            # never with the rotating wing, and cannot change the rest cel.
            hair_id=order.index('hair_back')+1
            near_sleeves=neighborhood_of(np.isin(owner,[order.index(n)+1 for n in ('arm_left','torso','lap')]),(1,3,7,13,16))
            donor_match=donor_distance('hair_back')<24.
            support=(owner==hair_id)&(aligned[...,3]==255)&near_sleeves&donor_match
            support&=(xx>270)&(xx<424)&(yy>410)&(yy<1035)
            support&=(pigment[...,0]-pigment[...,2]>7)
            part[support]=aligned[support]
            print(pose, "authored hair underlap locked to sleeve", int(support.sum()),flush=True)
            # Pinned collar and moving head both contain an authored
            # neck edge. Duplicate only the original opaque skin/ink
            # immediately above their join, beneath the existing head.
            # The head completely hides this narrow support at rest.
            head_id=order.index('head')+1
            near_collar=neighborhood_of(owner==order.index('torso')+1,(1,3,7,13,16))
            neck_support=(owner==head_id)&(aligned[...,3]==255)&near_collar
            neck_support&=(xx>550)&(xx<700)&(yy>370)&(yy<475)
            neck_support&=(donors['head'][...,3]>100)|(donors['torso'][...,3]>100)
            part[neck_support]=aligned[neck_support]
            print(pose, "authored neck/collar overlap",int(neck_support.sum()),flush=True)
            # The upper curl can move away by several logical pixels from
            # the collar's affine. Its supplied hair donor confirms the
            # original opaque paint here. Keep this small hidden strip
            # beneath the joined curl, just as at the lower sleeve contact.
            upper_support=(owner>i)&curl_contact&(donors['hair_back'][...,3]>120)
            upper_support&=(donor_distance('hair_back')<32.)
            part[upper_support]=aligned[upper_support]
            print(pose, "authored upper curl hidden overlap",int(upper_support.sum()),flush=True)
        parts[k]=Image.fromarray(part)
    comp, owners = base.layer_stack(order,parts)
    assert np.array_equal(aligned,np.asarray(comp)), pose
    return order,parts,comp,owners


def emit(pose, order, parts, comp, owner, scratch):
    old = (base.OUT/pose if pose not in base.SEATED_ORDER else base.SEATED/'authored_v3'/pose)
    definition = next(old.glob('*.rig.tres'))
    d = OUT/pose
    d.mkdir(parents=True,exist_ok=True)
    raw = scratch/pose
    raw.mkdir(parents=True,exist_ok=True)
    records = {}
    for key in order:
        px = np.asarray(parts[key]).copy()
        px[px[...,3]<16]=0
        alpha = Image.fromarray(px).getchannel('A')
        # Even cut bounds guarantee integer logical-pixel registration.
        x0,y0,x1,y1 = alpha.getbbox()
        x0,y0 = max(0,(x0//2)*2-6),max(0,(y0//2)*2-6)
        x1,y1 = min(alpha.width,((x1+1)//2)*2+6),min(alpha.height,((y1+1)//2)*2+6)
        dest=d/(key+'.res')
        Image.fromarray(px[y0:y1,x0:x1]).save(raw/(key+'.png'),optimize=True)
        records[key] = [resource(dest),[x0//2,y0//2],[(x1-x0)//2,(y1-y0)//2]]
    relief = d/'form.res'
    form(pose,comp,owner,order).save(raw/'form.png',optimize=True)
    p = definition.read_text()
    def patch(m):
        block=m.group(0)
        key=re.search(r'^key = "(.*?)"',block,re.M)
        if not key:
            return block
        path, origin, size = records[key[1]]
        repl={'packed_texture_path':f'"{path}"',
              'content_offset':f'Vector2({origin[0]}, {origin[1]})',
              'content_size':f'Vector2({size[0]}, {size[1]})'}
        for lhs,rhs in repl.items():
            block=re.sub(r'^'+lhs+r' = .*$',f'{lhs} = {rhs}',block,flags=re.M)
        return block
    p=re.sub(r'\[sub_resource type="Resource"[^\]]*\].*?(?=\n\[|\Z)',patch,p,flags=re.S)
    p=re.sub(r'^composite_normal = ".*?"$',f'composite_normal = "{resource(relief)}"',p,flags=re.M)
    output=d/definition.name
    output.write_text(p)
    print(f'{pose} · {len(order)} layers · {comp.width}×{comp.height} registered source · {output.name}',flush=True)


def main():
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument('--sources',required=True,type=Path)
    parser.add_argument('--scratch',required=True,type=Path,help='image intermediates outside the Godot checkout')
    mode=parser.add_mutually_exclusive_group()
    mode.add_argument('--seated-only',action='store_true')
    mode.add_argument('--standing-only',action='store_true')
    opt = parser.parse_args()
    opt.scratch = opt.scratch.resolve()
    if opt.scratch.is_relative_to(ROOT):
        raise SystemExit('Put --scratch outside the active Godot checkout.')
    # The current drawings must be the same authorized artwork deployed by
    # the previous materials pass, not another broadly similar download.
    provenance=json.loads((base.OUT/'supplied_provenance.json').read_text())
    for entry in provenance.values():
        for item in entry['source_files'].values():
            assert hashlib.sha256((opt.sources/item['file']).read_bytes()).hexdigest()==item['sha256']
    build = lambda pose, *args: emit(pose,*args,opt.scratch)
    if not opt.seated_only:
        import angel_standing_overlap
        complete={}
        def standing_build(pose, order, parts, comp, owner):
            complete[pose]={k:parts[k] for k in ('wing_l','wing_r')}
            build(pose,*angel_standing_overlap.fix(pose,order,parts,comp,owner,complete))
        base.raw_art(opt.sources,registered=standing_build)
    if not opt.standing_only:
        for p in base.SEATED_ORDER:
            build(p,*seated(p,opt.sources))

if __name__ == '__main__':
    main()
