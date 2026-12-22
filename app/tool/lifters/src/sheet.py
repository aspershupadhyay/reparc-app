import sys,glob;from PIL import Image
f=sorted(glob.glob(sys.argv[1]+'/*.png'));c=int(sys.argv[3]);w=int(sys.argv[4]) if len(sys.argv)>4 else 450
I=[Image.open(x).convert('RGB') for x in f];h=int(I[0].height*w/I[0].width);o=Image.new('RGB',(c*w,-(-len(I)//c)*h))
for i,x in enumerate(I):o.paste(x.resize((w,h),Image.LANCZOS),(i%c*w,i//c*h))
o.save(sys.argv[2])
