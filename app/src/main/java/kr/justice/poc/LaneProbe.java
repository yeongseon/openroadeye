package kr.justice.poc;

/** Experimental photometric straight-line probe. NOT a trained lane/violation model. */
final class LaneProbe {
    static final class Line {
        final float xTop, xBottom, support;
        Line(float a,float b,float s){xTop=a;xBottom=b;support=s;}
        float xAt(float y){return xTop+(xBottom-xTop)*(y-.55f)/.38f;}
    }
    static Line find(int[] rgb,int w,int h,boolean left) {
        Line best=null;
        // Fit coarse perspective lines from y=.55 to .93 of the image.
        for(int i=0;i<=12;i++) for(int j=0;j<=18;j++) {
            float a=left?.25f+i*.02f:.51f+i*.02f;
            float b=left?.04f+j*.024f:.528f+j*.024f;
            if(left ? b>=a-.035f : b<=a+.035f) continue;
            int hits=0, gaps=0, run=0, sections=0;
            for(int k=0;k<32;k++) {
                float t=k/31f;
                int y=Math.round((.55f+.38f*t)*(h-1));
                int x=Math.round((a+(b-a)*t)*(w-1));
                boolean hit=false;
                for(int d=-2;d<=2;d++) {
                    int p=x+d;if(p<5||p>=w-5)continue;
                    int c=rgb[y*w+p], l=rgb[y*w+p-5],r=rgb[y*w+p+5];
                    if(mark(c)&&brightness(c)>Math.min(brightness(l),brightness(r))+22){hit=true;break;}
                }
                if(hit){hits++;run=0;sections|=1<<(k/8);}else{run++;gaps=Math.max(gaps,run);}
            }
            float score=hits/32f;
            if(score>=.78f && gaps<=4 && sections==15 && (best==null||score>best.support))best=new Line(a,b,score);
        }
        return best;
    }
    private static int brightness(int c){return ((c>>16&255)*3+(c>>8&255)*6+(c&255))/10;}
    private static boolean mark(int c){int r=c>>16&255,g=c>>8&255,b=c&255;return (Math.min(r,Math.min(g,b))>155&&Math.max(r,Math.max(g,b))-Math.min(r,Math.min(g,b))<50)||(r>150&&g>115&&r-b>45&&g-b>30);}
}
