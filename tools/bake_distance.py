"""Build a conservative empty-space map directly from the native Before volume blocks."""
import argparse
import json
from pathlib import Path

import numpy as np
from PIL import Image
from scipy.ndimage import distance_transform_cdt

SIDE = 16
ART = Path(__file__).resolve().parents[1] / "fire/art"


def channel_support(words, neutral):
    hi, lo = words & 255, (words >> 8) & 255
    if np.any(hi < lo):
        raise ValueError("Unexpected BC endpoint convention")
    # An interpolated code in a non-constant block is conservatively occupied.
    # This remains valid across implementations of BC interpolation and rounding.
    texels = np.empty((*words.shape, 4, 4), bool)
    for i in range(16):
        code = (words >> (16+3*i)) & 7
        texels[...,i//4,i%4] = np.where(code==0,hi!=neutral,
                                        np.where(code==1,lo!=neutral,(hi!=neutral)|(lo!=neutral)))
    depth,rows,cols = words.shape
    return texels.transpose(0,1,3,2,4).reshape(depth,4*rows,4*cols)


def integral_frame(atlas, size, i, campfire):
    w,h,d = size
    x,y,z = i%4*(w//4), i//4%4*(h//4), i//16*d
    blocks = atlas[z:z+d,y:y+h//4,x:x+w//4]
    live = channel_support(blocks[...,0],24 if campfire else 0)
    if not campfire:
        live |= channel_support(blocks[...,1],0)
    result = np.pad(live,((1,0),(1,0),(1,0)))
    for axis in range(3):
        result = result.cumsum(axis,dtype=np.int32)
    return result


def occupied(integral, crop, union, pad):
    size = np.array(integral.shape[::-1])-1
    cell_edges = np.arange(SIDE+1)[:,None]/SIDE
    # The shader clamps to texel centres after transforming into each source frame.
    scale = (union[3:]-union[:3])/(crop[3:]-crop[:3])
    offset = (union[:3]-crop[:3])/(crop[3:]-crop[:3])
    lower = np.floor(((cell_edges[:-1]-pad)*scale+offset)*size-0.5-1e-5).astype(int)
    upper = np.ceil(((cell_edges[1:]+pad)*scale+offset)*size-0.5+1e-5).astype(int)
    x0,y0,z0 = np.clip(lower,0,size-1).T
    x1,y1,z1 = (np.clip(upper,0,size-1)+1).T
    def corner(z,y,x):
        return integral[np.ix_(z,y,x)]
    count = (corner(z1,y1,x1)-corner(z0,y1,x1)-corner(z1,y0,x1)-corner(z1,y1,x0)
             +corner(z0,y0,x1)+corner(z0,y1,x0)+corner(z1,y0,x0)-corner(z0,y0,x0))
    return count>0


def bake(directory):
    fields = {"plume":{"size":[96,128,96],"frames":96,"bounds":[]}}
    fields.update(json.loads((ART/"gallery_fields.json").read_text(encoding="utf8")))
    maps,offsets = [],{}
    for key,field in fields.items():
        size = field["size"]
        w,h,d = size
        count = field["frames"]
        campfire = key=="plume"
        atlas = np.memmap(directory/(key+".bc"),"<u8","r",shape=(d*(count//16),h,w,1 if campfire else 2))
        if atlas.nbytes != (directory/(key+".bc")).stat().st_size:
            raise ValueError(f"Unexpected block count in {key}")
        crops = np.array(field["bounds"] or [[0,0,0,1,1,1]]*count)
        # Campfire turbulence and its two rise offsets are applied after the wind warp.
        pad = np.array([.0211,.0231,.0211]) if campfire else np.zeros(3)
        offsets[key] = len(maps)
        first = current = integral_frame(atlas,size,0,campfire)
        for i in range(count):
            j = min(i+1,count-1) if field["bounds"] else (i+1)%count
            following = first if j==0 else current if j==i else integral_frame(atlas,size,j,campfire)
            a,b = crops[i],crops[j]
            union = np.r_[np.minimum(a[:3],b[:3]),np.maximum(a[3:],b[3:])]
            live = occupied(current,a,union,pad) | occupied(following,b,union,pad)
            distance = distance_transform_cdt(~live,metric="chessboard") if live.any() else np.full(live.shape,SIDE)
            maps.append(distance.astype(np.uint8))
            current = following
    Image.fromarray(np.array(maps).reshape(-1,SIDE*SIDE)).save(ART/"empty_space.png")
    (ART/"distance_frames.json").write_text(json.dumps(offsets)+"\n",encoding="utf8")
    print(len(maps),"frame-pair distance grids")


if __name__=="__main__":
    parser=argparse.ArgumentParser(description=__doc__)
    parser.add_argument("directory",type=Path)
    bake(parser.parse_args().directory)
