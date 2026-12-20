package kr.justice.poc;

import android.Manifest;
import android.content.*;
import android.content.pm.PackageManager;
import android.graphics.*;
import android.os.*;
import android.view.*;
import android.widget.*;
import androidx.activity.ComponentActivity;
import androidx.camera.core.*;
import androidx.camera.lifecycle.ProcessCameraProvider;
import androidx.lifecycle.Lifecycle;
import androidx.core.content.ContextCompat;
import com.google.mediapipe.framework.image.BitmapImageBuilder;
import com.google.mediapipe.framework.image.MPImage;
import com.google.mediapipe.tasks.core.BaseOptions;
import com.google.mediapipe.tasks.vision.objectdetector.ObjectDetector;
import com.google.mediapipe.tasks.components.containers.Detection;
import com.google.mlkit.vision.common.InputImage;
import com.google.mlkit.vision.text.*;
import com.google.mlkit.vision.text.korean.KoreanTextRecognizerOptions;
import java.util.*;
import java.util.concurrent.*;
import java.util.concurrent.atomic.AtomicBoolean;
import java.util.concurrent.atomic.AtomicInteger;

public class MainActivity extends ComponentActivity {
    private final ExecutorService worker=Executors.newSingleThreadExecutor();
    private final AtomicBoolean ocrBusy=new AtomicBoolean();
    private final AtomicInteger epoch=new AtomicInteger();
    private ProcessCameraProvider provider;
    private ObjectDetector detector;
    private TextRecognizer recognizer;
    private ImageView image;
    private TextView status, plate, note;
    private Button toggle;
    private volatile boolean running=false;
    private volatile String ocrStatus="미검증";
    private long start,lastFrame,lastOcr,lastTime,totalMs,frames,carFrames,ocrAttempts,ocrReads,crossings;
    private volatile long confirmedReads;
    private int maxMs;
    private RectF prior;
    private LaneProbe.Line prevL,prevR;
    private int stableL,stableR, priorSideL,priorSideR;
    private long lastCross;
    private volatile String lastMetrics="";
    private int track=0;
    private volatile int activeTrack=0;
    private String priorPlate="";
    private int matches=0;
    private volatile boolean closed=false;

    @Override public void onCreate(Bundle b){
        super.onCreate(b);
        getWindow().addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON);
        LinearLayout root=new LinearLayout(this);root.setOrientation(LinearLayout.HORIZONTAL);root.setBackgroundColor(0xff111a23);
        image=new ImageView(this);image.setBackgroundColor(0xff090d12);image.setScaleType(ImageView.ScaleType.FIT_CENTER);
        root.addView(image,new LinearLayout.LayoutParams(0,-1,3));
        LinearLayout panel=new LinearLayout(this);panel.setPadding(dp(14),dp(8),dp(14),dp(8));panel.setOrientation(LinearLayout.VERTICAL);
        ScrollView scroll=new ScrollView(this);scroll.addView(panel);root.addView(scroll,new LinearLayout.LayoutParams(0,-1,2));
        TextView title=label("정의구현  /  실기기 PoC",19);panel.addView(title);
        note=label("정차 후 시작·종료. 실선 추정은 실험용이며 신고 판정이 아닙니다. 영상·번호판은 저장하거나 전송하지 않습니다.",12);panel.addView(note);
        status=label("카메라 준비 전",14);panel.addView(status);
        plate=label("OCR: 미검증",15);panel.addView(plate);
        toggle=new Button(this);toggle.setText("테스트 시작");panel.addView(toggle);
        toggle.setOnClickListener(v->{if(running)stop();else if(checkSelfPermission(Manifest.permission.CAMERA)==PackageManager.PERMISSION_GRANTED)start();else requestPermissions(new String[]{Manifest.permission.CAMERA},42);});
        Button copy=new Button(this);copy.setText("성능 결과 복사 (번호판 제외)");panel.addView(copy);
        copy.setOnClickListener(v->{if(running){Toast.makeText(this,"먼저 테스트를 종료하세요",Toast.LENGTH_SHORT).show();return;}((android.content.ClipboardManager)getSystemService(CLIPBOARD_SERVICE)).setPrimaryClip(ClipData.newPlainText("Justice PoC",lastMetrics));Toast.makeText(this,"성능 결과 복사",Toast.LENGTH_SHORT).show();});
        setContentView(root);
        recognizer=TextRecognition.getClient(new KoreanTextRecognizerOptions.Builder().build());
    }
    private TextView label(String s,int size){TextView t=new TextView(this);t.setText(s);t.setTextSize(size);t.setTextColor(0xffe1edf6);t.setPadding(0,dp(5),0,dp(5));return t;}
    private int dp(int d){return (int)(d*getResources().getDisplayMetrics().density+.5f);}
    @Override public void onRequestPermissionsResult(int r,String[] p,int[] g){super.onRequestPermissionsResult(r,p,g);if(r==42&&g.length>0&&g[0]==PackageManager.PERMISSION_GRANTED)start();else status.setText("카메라 권한이 필요합니다.");}
    private void start(){
        final int session=epoch.incrementAndGet();running=true;toggle.setText("테스트 종료");status.setText("모델 / 카메라 초기화…");plate.setText("OCR: 미검증");
        worker.execute(()->{
            start=SystemClock.elapsedRealtime();lastFrame=lastOcr=lastTime=totalMs=frames=carFrames=ocrAttempts=ocrReads=crossings=confirmedReads=lastCross=0;
            maxMs=stableL=stableR=priorSideL=priorSideR=0;prior=null;prevL=prevR=null;activeTrack=++track;priorPlate="";matches=0;ocrStatus="미검증";
            try {
                if(detector==null)detector=ObjectDetector.createFromOptions(this,ObjectDetector.ObjectDetectorOptions.builder()
                  .setBaseOptions(BaseOptions.builder().setModelAssetPath("efficientdet_lite0.tflite").build()).setScoreThreshold(.40f).setMaxResults(15).build());
                runOnUiThread(()->bind(session));
            }catch(Exception e){runOnUiThread(()->fail(session,e));}
        });
    }
    private void bind(int session){
        if(!running||session!=epoch.get()||!getLifecycle().getCurrentState().isAtLeast(Lifecycle.State.STARTED))return;
        var future=ProcessCameraProvider.getInstance(this);
        future.addListener(()->{
            if(!running||session!=epoch.get())return;
            try{
                provider=future.get();provider.unbindAll();
                ImageAnalysis analysis=new ImageAnalysis.Builder().setTargetResolution(new android.util.Size(1920,1080))
                 .setTargetRotation(getWindowManager().getDefaultDisplay().getRotation())
                 .setBackpressureStrategy(ImageAnalysis.STRATEGY_KEEP_ONLY_LATEST).build();
                analysis.setAnalyzer(worker,p->analyze(p,session));
                provider.bindToLifecycle(this,CameraSelector.DEFAULT_BACK_CAMERA,analysis);
            }catch(Exception e){fail(session,e);}
        },ContextCompat.getMainExecutor(this));
    }
    private void fail(int session,Exception e){if(session!=epoch.get())return;stop();status.setText("실행 오류: "+e.getClass().getSimpleName()+" / "+e.getMessage());}
    private void stop(){
        running=false;final int session=epoch.incrementAndGet();if(provider!=null)provider.unbindAll();toggle.setText("테스트 시작");image.setImageDrawable(null);plate.setText("OCR: 종료 (메모리 초기화)");
        worker.execute(()->{priorPlate="";matches=0;ocrStatus="미검증";lastMetrics=metrics();runOnUiThread(()->{if(!running&&epoch.get()==session)status.setText("종료\n"+lastMetrics);});});
    }
    private String metrics(){
        double sec=Math.max(.001,(SystemClock.elapsedRealtime()-start)/1000d);
        return String.format(Locale.US,"%s / Android %s\n%.0f초 | %d frames | %.1f FPS\n처리 평균 %.0fms / 최대 %dms\n차량 포함 프레임 %d\nOCR 요청 %d / 형식 일치 %d / 연속일치 %d\n선 횡단 후보 %d (실험)\n온도 상태 %s",Build.MODEL,Build.VERSION.RELEASE,sec,frames,frames/sec,frames==0?0:totalMs/(double)frames,maxMs,carFrames,ocrAttempts,ocrReads,confirmedReads,crossings,thermal());
    }
    private String thermal(){if(Build.VERSION.SDK_INT>=29)return String.valueOf(((PowerManager)getSystemService(POWER_SERVICE)).getCurrentThermalStatus());return "미지원";}
    private void analyze(ImageProxy p,int session){
        Bitmap raw=null,up=null,small=null,display=null;
        try {
            long now=SystemClock.elapsedRealtime();
            if(!running||epoch.get()!=session||now-lastFrame<100)return;lastFrame=now;
            raw=p.toBitmap();Matrix matrix=new Matrix();matrix.postRotate(p.getImageInfo().getRotationDegrees());up=Bitmap.createBitmap(raw,0,0,raw.getWidth(),raw.getHeight(),matrix,true);
            int w=up.getWidth(),h=up.getHeight();
            int dw=Math.min(640,w),dh=Math.max(1,h*dw/w);
            small=Bitmap.createScaledBitmap(up,dw,dh,true);
            List<RectF> cars=new ArrayList<>();
            MPImage mp=new BitmapImageBuilder(small).build();
            try{
                for(Detection d:detector.detect(mp).detections()){
                    if(d.categories().isEmpty())continue;
                    String n=d.categories().get(0).categoryName();
                    if(Arrays.asList("car","truck","bus","motorcycle").contains(n)){
                        RectF k=new RectF(d.boundingBox());k.set(k.left/dw,k.top/dh,k.right/dw,k.bottom/dh);cars.add(k);
                    }
                }
            }finally{mp.close();}
            int lw=320,lh=Math.max(1,h*lw/w);
            Bitmap lane=Bitmap.createScaledBitmap(up,lw,lh,true);int[] rgb=new int[lw*lh];lane.getPixels(rgb,0,lw,0,0,lw,lh);if(lane!=up)lane.recycle();
            LaneProbe.Line l=LaneProbe.find(rgb,lw,lh,true),r=LaneProbe.find(rgb,lw,lh,false);
            stableL=stable(prevL,l)?stableL+1:0;stableR=stable(prevR,r)?stableR+1:0;prevL=l;prevR=r;
            RectF current=choose(cars);
            if(!cars.isEmpty())carFrames++;
            if(current==null||prior==null||iou(current,prior)<.20f||now-lastTime>800){
                activeTrack=++track;priorSideL=priorSideR=0;ocrStatus="미검증";priorPlate="";matches=0;
            }
            if(current!=null){
                int sl=side(current,l,stableL),sr=side(current,r,stableR);
                if(((sl!=0&&priorSideL!=0&&sl!=priorSideL)||(sr!=0&&priorSideR!=0&&sr!=priorSideR))&&now-lastCross>2500){crossings++;lastCross=now;}
                if(sl!=0)priorSideL=sl;else if(stableL<3)priorSideL=0;
                if(sr!=0)priorSideR=sr;else if(stableR<3)priorSideR=0;
                if(now-lastOcr>=900&&!ocrBusy.get())ocr(up,current,session,activeTrack,now);
            }
            prior=current;lastTime=now;
            display=small.copy(Bitmap.Config.ARGB_8888,true);Canvas c=new Canvas(display);Paint paint=new Paint(3);paint.setStyle(Paint.Style.STROKE);paint.setStrokeWidth(2);
            for(RectF box:cars){paint.setColor(box==current?0xff35df94:0xff57bcf7);c.drawRect(box.left*dw,box.top*dh,box.right*dw,box.bottom*dh,paint);}
            paint.setColor(0xffffd25c);for(LaneProbe.Line line:new LaneProbe.Line[]{l,r})if(line!=null)c.drawLine(line.xTop*dw,.55f*dh,line.xBottom*dw,.93f*dh,paint);
            frames++;int ms=(int)(SystemClock.elapsedRealtime()-now);totalMs+=ms;maxMs=Math.max(maxMs,ms);
            String m=metrics()+"\n입력 "+w+"×"+h+" | 탐지 "+cars.size()+"대";
            Bitmap output=display;display=null;
            runOnUiThread(()->{if(running&&epoch.get()==session){image.setImageBitmap(output);status.setText(m);plate.setText("OCR: "+ocrStatus);}else output.recycle();});
        }catch(Exception e){runOnUiThread(()->fail(session,e));}
        finally{p.close();if(display!=null)display.recycle();if(small!=null&&small!=up&&small!=raw)small.recycle();if(up!=null&&up!=raw)up.recycle();if(raw!=null)raw.recycle();}
    }
    private boolean stable(LaneProbe.Line a,LaneProbe.Line b){return a!=null&&b!=null&&Math.abs(a.xTop-b.xTop)<.045&&Math.abs(a.xBottom-b.xBottom)<.06;}
    private int side(RectF b,LaneProbe.Line line,int n){if(line==null||n<3||b.bottom<.55f||b.bottom>.93f)return 0;float d=b.centerX()-line.xAt(b.bottom);return d>.035f?1:d<-.035f?-1:0;}
    private float iou(RectF a,RectF b){float intersection=Math.max(0,Math.min(a.right,b.right)-Math.max(a.left,b.left))*Math.max(0,Math.min(a.bottom,b.bottom)-Math.max(a.top,b.top));return intersection/Math.max(.0001f,a.width()*a.height()+b.width()*b.height()-intersection);}
    private RectF choose(List<RectF> boxes){RectF best=null;float score=-1;for(RectF b:boxes){float v=prior!=null&&iou(b,prior)>.2f?2+iou(b,prior):b.width()*b.height();if(v>score){score=v;best=b;}}return best;}
    private void ocr(Bitmap full,RectF car,int session,int id,long now){
        int w=full.getWidth(),h=full.getHeight();
        int x=Math.max(0,(int)(car.left*w)),y=Math.max(0,(int)((car.top+car.height()*.45f)*h)),right=Math.min(w,(int)(car.right*w)),bottom=Math.min(h,(int)(car.bottom*h));
        if(right-x<90||bottom-y<35||!ocrBusy.compareAndSet(false,true))return;
        lastOcr=now;ocrAttempts++;
        Bitmap region=Bitmap.createBitmap(full,x,y,right-x,bottom-y);
        Bitmap crop=region.copy(Bitmap.Config.ARGB_8888,false);if(region!=full)region.recycle();
        recognizer.process(InputImage.fromBitmap(crop,0)).addOnCompleteListener(task->{
            crop.recycle();ocrBusy.set(false);
            if(closed)return;
            try{worker.execute(()->{
                if(!running||epoch.get()!=session||activeTrack!=id)return;
                if(!task.isSuccessful()){ocrStatus="오류 / 미판독";return;}
                String p=PlateText.candidate(task.getResult().getText());
                if(p==null){priorPlate="";matches=0;ocrStatus="판독 불가";return;}
                ocrReads++;
                if(p.equals(priorPlate))matches++;else {priorPlate=p;matches=1;}
                if(matches==2)confirmedReads++;
                ocrStatus=p+(matches>=2?" (2회 이상 일치·미검증)":" (후보)");
            });}catch(RejectedExecutionException ignored){}
        });
    }
    @Override protected void onStop(){if(running)stop();super.onStop();}
    @Override protected void onDestroy(){closed=true;worker.execute(()->{if(detector!=null)detector.close();recognizer.close();});worker.shutdown();super.onDestroy();}
}
