"""Where hair starts: signed distance-like field over the head (metres, positive inside the hair). Shared by the painted scalp and the strands."""
import numpy as np
_ss=lambda a,b,x:np.clip((x-a)/(b-a),0,1)**2*(3-2*np.clip((x-a)/(b-a),0,1))
def hairline(P,em,man):
    s=P.shape; P=P.reshape(-1,3); ax=np.abs(P[:,0]); y0=em[1]+(.066 if man else .061); top=P[:,1]-(y0-np.clip(ax-.030,0,1)*(.55 if man else .45)); nape=em[1]-(.075 if man else .062); back=P[:,1]-nape; sb=P[:,1]-(em[1]-.018 if man else em[1]-.012)
    temple=np.minimum(sb,(em[2]-(.052 if man else .046)-.35*np.clip(em[1]+.045-P[:,1],0,1))-P[:,2]); o=np.where(P[:,2]>em[2]-.095,np.maximum(top,temple),back); return o.reshape(s[:-1])
def notear(P,em,man):
    """true where the skin is not the ear (outline measured on each head, 2 mm of margin)"""
    y=P[...,1]-(em[1]-(.031 if man else .029)); z=P[...,2]-(em[2]-(.083 if man else .076))+.24*y; return (y/(.030 if man else .0255))**2+(z/(.0185 if man else .0165))**2>1
