package kr.justice.poc;
import org.junit.Test;
import static org.junit.Assert.*;
import java.util.Arrays;
public class LaneProbeTest {
 @Test public void syntheticSolid(){int w=320,h=180;int[] a=new int[w*h];Arrays.fill(a,0xff404040);for(int y=(int)(.55*(h-1));y<=(int)(.93*(h-1))+1;y++){float t=(y/(float)(h-1)-.55f)/.38f;int x=Math.round((.39f+(.16f-.39f)*t)*(w-1));for(int d=-2;d<=2;d++)a[y*w+x+d]=0xffeeeeee;}assertNotNull(LaneProbe.find(a,w,h,true));}
 @Test public void blankRejected(){int[] a=new int[320*180];Arrays.fill(a,0xff404040);assertNull(LaneProbe.find(a,320,180,true));}
}
