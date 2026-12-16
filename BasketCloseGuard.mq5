// BasketCloseGuard 2.02 | x64 Windows desktop terminal | exits only
#property strict
#property version "2.02"
#property description "Ticket exits. Snapshot only by default. Test on isolated Demo. Starts disarmed."

// Windows x64 ABI: handles and message parameters use 64-bit long.
// No external application, custom library, or MQL include is required.
#import "kernel32.dll"
   uint GetCurrentProcessId();
#import
#import "user32.dll"
   int IsWindow(long hwnd);
   int IsChild(long parent,long child);
   int IsWindowEnabled(long hwnd);
   int IsWindowVisible(long hwnd);
   uint GetWindowThreadProcessId(long hwnd,uint &pid[]);
   long GetAncestor(long hwnd,uint flag);
   long GetLastActivePopup(long hwnd);
   long GetWindow(long hwnd,uint command);
   long FindWindowExW(long parent,long after,long nullClass,long nullTitle);
   int GetClassNameW(long hwnd,ushort &buffer[],int size);
   int GetWindowLongW(long hwnd,int index);
   int GetDlgCtrlID(long hwnd);
   long GetDlgItem(long parent,int id);
   long GetMenu(long hwnd);
   long GetSubMenu(long menu,int index);
   int GetMenuItemCount(long menu);
   uint GetMenuItemID(long menu,int index);
   uint GetMenuState(long menu,uint index,uint flags);
   int GetMenuStringW(long menu,uint index,ushort &buffer[],int size,uint flags);
   int PostMessageW(long hwnd,uint msg,long wp,long lp);
   long SendMessageTimeoutW(long hwnd,uint msg,long wp,long lp,uint flags,uint timeout,long &result[]);
   long SendMessageTimeoutA(long hwnd,uint msg,long wp,uchar &text[],uint flags,uint timeout,long &result[]);
#import

enum BCGExitRule {
   AT_OR_ABOVE_THRESHOLD=0,
   LOSS_BELOW_LIMIT_OR_PROFIT=1
};
enum BCGDemoUnit {
   DEMO_USD=0 // USD
};
enum BCGLiveUnit {
   USC=0,
   USD=1
};

input group "General"
input bool DryRun=true;
input BCGExitRule ExitRule=AT_OR_ABOVE_THRESHOLD;
input bool ContinuousDailyMonitoring=true;
input bool IncludeNewPositions=false;
input uint MinCloseIntervalMs=200;
input group "Demo only"
input bool AllowDemo=false;
input long DemoLogin=0;
input string DemoServer="";
input BCGDemoUnit DemoCurrency=DEMO_USD;
input double DemoUSDThreshold=-900.00;
input group "Live only"
input bool AllowLive=false;
input long LiveLogin=0;
input string LiveServer="";
input BCGLiveUnit LiveCurrency=USC;
input double LiveThreshold=-900.00;

struct Item { ulong ticket,id; };
Item batch[];
struct FailedItem { ulong ticket,id; double remaining; string reason; };
FailedItem rejected[];
int sharedLock=INVALID_HANDLE;
long lockLogin=0;
string lockServer="",sharedMarker="";
bool preflight=false,preflightClosing=false,returnToBatch=false;
ulong menuWait=0,settleUntil=0;
long tabControl=0,sheetTab=0;
int tabCount=0,tabIndex=-1,originalTab=-1,preferredTab=-1,scanned=0;
string positiveDigits="",negativeDigits="",basketText="";
int moneyScale=0,vsZero=0,vsLimit=0;
int lockFile=INVALID_HANDLE,indexNow=0,passes=0,attempts=0;
bool armed=false,live=false,busy=false,waiting=false,ambiguous=false,paused=false;
bool preview=false,blocked=false,conflictingReply=false;
long sessionDay=0;
string lastDecision="",lastWindow="";
ulong confirmUntil=0,sentAt=0;
double beforeLots=0;
string cycle="",marker="",prefix="BCG.",lastStatus="";
uint requestId=0;
ulong orderId=0;
double confirmedLots=0;
bool stopping=false,completed=false,serverClosed=false,committed=false;
int maxChars=42,visited=0,optionsId=0,resolved=0,attemptCount=0;
uint processId=0;
long mainWindow=0,chartWindow=0,dialog=0,checkBox=0;
ulong nextSample=0,nextDraw=0,nextSend=0,uiDeadline=0,generation=0,reviewUntil=0;
string displayedState="",lastResult="No execution yet";
long verifiedAt=0;
bool lateExposure=false;

datetime UTCNow(){return TimeGMT();}
long IST(long utc){return utc+19800;}
long DayIST(long utc){return IST(utc)/86400;}
bool Window(long utc){
   long s=IST(utc)%86400;
   return s>=58500 && s<86400;
}
// Inputs are immutable for this attachment. Never round a comparison to display precision.
string Scope(){return IncludeNewPositions?"ACCOUNT_WIDE_CLEANUP":"SNAPSHOT_ONLY";}
string Stamp(long when){
   return TimeToString((datetime)when,TIME_DATE)+" "+TimeToString((datetime)when,TIME_SECONDS);
}
double Limit(){return live?LiveThreshold:DemoUSDThreshold;}
string Currency(){
   if(!live) return DemoCurrency==DEMO_USD?"USD":"";
   if(LiveCurrency==USC) return "USC";
   if(LiveCurrency==USD) return "USD";
   return "";
}
// Each MT5 double is a separate monetary input. Prefer cents only when
// they reproduce that double. Otherwise search 1..17 significant digits.
string Amount(double value){
   if(!MathIsValidNumber(value)) return "INVALID";
   if(value==0) return "0.00";
   if(MathAbs(value)<1e15){
      string cents=DoubleToString(value,2);
      if(StringToDouble(cents)==value) return cents;
   }
   for(int i=1;i<=17;i++){
      string s=StringFormat("%."+IntegerToString(i)+"g",value);
      if(StringToDouble(s)==value) return s;
   }
   return "INVALID";
}
string Padding(int n){
   string s="";
   for(int i=0;i<n;i++) s+="0";
   return s;
}
string StripLeading(string s){
   int first=0,n=StringLen(s);
   while(first+1<n && StringGetCharacter(s,first)==48) first++;
   return StringSubstr(s,first);
}
// Non-negative decimal integers. For subtraction a must be >= b.
string Combine(string a,string b,bool subtract){
   int i=StringLen(a)-1,j=StringLen(b)-1,carry=0;
   string out="";
   while(i>=0 || j>=0){
      int digit=carry;
      if(i>=0) digit+=StringGetCharacter(a,i--)-48;
      if(j>=0) digit+=(subtract?-1:1)*(StringGetCharacter(b,j--)-48);
      carry=digit<0?-1:(digit>=10?1:0);
      out=IntegerToString(digit-carry*10)+out;
   }
   if(carry>0) out="1"+out;
   return StripLeading(out);
}
int CompareSides(){
   int diff=StringLen(positiveDigits)-StringLen(negativeDigits);
   if(diff!=0) return diff>0?1:-1;
   return StringCompare(positiveDigits,negativeDigits);
}
bool AddMoney(double value){
   if(!MathIsValidNumber(value)) return false;
   if(value==0) return true;
   string s=Amount(MathAbs(value));
   int expAt=StringFind(s,"e");
   if(expAt<0) expAt=StringFind(s,"E");
   int power=0;
   if(expAt>=0){
      power=(int)StringToInteger(StringSubstr(s,expAt+1));
      if(power< -340 || power>308) return false;
      s=StringSubstr(s,0,expAt);
   }
   int dot=StringFind(s,"."),scale=-power;
   if(dot>=0){
      scale+=StringLen(s)-dot-1;
      s=StringSubstr(s,0,dot)+StringSubstr(s,dot+1);
   }
   if(StringLen(s)==0) return false;
   for(int i=0;i<StringLen(s);i++){
      int code=StringGetCharacter(s,i);
      if(code<48 || code>57) return false;
   }
   if(scale>moneyScale){
      string pad=Padding(scale-moneyScale);
      if(positiveDigits!="0") positiveDigits+=pad;
      if(negativeDigits!="0") negativeDigits+=pad;
      moneyScale=scale;
   }
   s+=Padding(moneyScale-scale);
   if(value<0) negativeDigits=Combine(negativeDigits,s,false);
   else positiveDigits=Combine(positiveDigits,s,false);
   return true;
}
string BasketAmount(){
   if(vsZero==0) return "0.00";
   string s=vsZero>0?Combine(positiveDigits,negativeDigits,true):Combine(negativeDigits,positiveDigits,true);
   if(StringLen(s)<=moneyScale) s=Padding(moneyScale+1-StringLen(s))+s;
   int point=StringLen(s)-moneyScale;
   string fraction=moneyScale==0?"":StringSubstr(s,point);
   int n=StringLen(fraction);
   while(n>2 && StringGetCharacter(fraction,n-1)==48) n--;
   return (vsZero<0?"-":"")+StringSubstr(s,0,point)+"."+
          (n>0?StringSubstr(fraction,0,n):"")+Padding(2-n);
}
string Settings(){
   return "currency="+Currency()+" threshold="+Amount(Limit());
}
string RuleName(){
   if(ExitRule==AT_OR_ABOVE_THRESHOLD) return "AT_OR_ABOVE_THRESHOLD";
   if(ExitRule==LOSS_BELOW_LIMIT_OR_PROFIT) return "LOSS_BELOW_LIMIT_OR_PROFIT";
   return "INVALID RULE";
}
bool RuleOK(){
   return MathIsValidNumber(Limit()) && (ExitRule==AT_OR_ABOVE_THRESHOLD ||
          (ExitRule==LOSS_BELOW_LIMIT_OR_PROFIT && Limit()<0));
}
// Snapshot freezes both comparisons before anything can redraw the chart.
bool Eligible(int n){
   if(n<=0 || !RuleOK()) return false;
   if(ExitRule==AT_OR_ABOVE_THRESHOLD) return vsLimit>=0;
   return vsLimit<0 || vsZero>0;
}
// Retain the original terminal lock too. FILE_COMMON joins installations
// under the same Windows profile. No share flags on either lock handle.
string ServerHash(string server){
   uchar encoded[],key[],digest[];
   if(StringToCharArray(server,encoded,0,WHOLE_ARRAY,CP_UTF8)<=1) return "";
   if(CryptEncode(CRYPT_HASH_SHA256,encoded,key,digest)!=32) return "";
   string hash="";
   for(int i=0;i<32;i++) hash+=StringFormat("%02X",(uint)digest[i]);
   return hash;
}
bool LockedAccount(){
   return lockFile!=INVALID_HANDLE && sharedLock!=INVALID_HANDLE &&
          AccountInfoInteger(ACCOUNT_LOGIN)==lockLogin && AccountInfoString(ACCOUNT_SERVER)==lockServer;
}
bool AcquireShared(){
   lockLogin=AccountInfoInteger(ACCOUNT_LOGIN);
   lockServer=AccountInfoString(ACCOUNT_SERVER);
   if(lockLogin<=0 || lockServer=="") return false;
   string hash=ServerHash(lockServer);
   if(StringLen(hash)!=64) return false;
   string key="BCG-"+(string)lockLogin+"-"+hash;
   sharedMarker=key+".review";
   marker="BCG-review-"+(string)lockLogin+".txt";
   sharedLock=FileOpen(key+".lock",FILE_COMMON|FILE_READ|FILE_WRITE|FILE_BIN);
   return LockedAccount();
}
bool ReviewPending(){
   return FileIsExist(marker) || FileIsExist(sharedMarker,FILE_COMMON);
}
bool Identity(){
   if(!LockedAccount()) return false;
   long login=AccountInfoInteger(ACCOUNT_LOGIN);
   string server=AccountInfoString(ACCOUNT_SERVER),ccy=AccountInfoString(ACCOUNT_CURRENCY);
   long mode=AccountInfoInteger(ACCOUNT_TRADE_MODE);
   string configured=Currency();
   if(configured=="" || configured!=ccy){
      Print("BCG ",live?"LIVE":"DEMO"," CURRENCY_MISMATCH configured=",configured," reported=",ccy);
      return false;
   }
   if(!RuleOK()){
      Print("BCG ",live?"LIVE":"DEMO"," INVALID_THRESHOLD rule=",RuleName(),
            " requires a finite value, strictly negative for loss-or-profit");
      return false;
   }
   if(login<=0 || server=="" || AccountInfoInteger(ACCOUNT_MARGIN_MODE)!=ACCOUNT_MARGIN_MODE_RETAIL_HEDGING ||
      AccountInfoInteger(ACCOUNT_FIFO_CLOSE)) return false;
   if(live) return AllowLive && mode==ACCOUNT_TRADE_MODE_REAL && login==LiveLogin &&
                   server==LiveServer;
   return AllowDemo && mode==ACCOUNT_TRADE_MODE_DEMO && login==DemoLogin && server==DemoServer;
}
// Neither an API error nor a stale success should be displayed as a verified OFF.
int AlgoState(){
   ResetLastError();
   long flag=TerminalInfoInteger(TERMINAL_TRADE_ALLOWED);
   if(GetLastError()!=0 || (flag!=0 && flag!=1)) return -1;
   return (int)flag;
}
bool VerifiedFlat(){
   ResetLastError();
   int count=PositionsTotal();
   return GetLastError()==0 && count==0;
}
bool Permissions(){
   return TerminalInfoInteger(TERMINAL_CONNECTED) && AlgoState()==1 &&
          MQLInfoInteger(MQL_TRADE_ALLOWED) && AccountInfoInteger(ACCOUNT_TRADE_ALLOWED) &&
          AccountInfoInteger(ACCOUNT_TRADE_EXPERT);
}
bool ValidSessionAt(long utc){
   return armed && !blocked && !IsStopped() && Identity() && sessionDay==DayIST(utc);
}
bool ValidSession(){return ValidSessionAt(UTCNow());}
bool Ready(){
   if(!ValidSession() || !Permissions()) return false;
   long utc=UTCNow();
   return sessionDay==DayIST(utc) && Window(utc);
}
bool MaySend(){return !DryRun && busy && !waiting && !stopping && Bound() && Ready();}

void Status(string msg){
   if(lastStatus!=msg){Print("BCG ",cycle," ",msg); lastStatus=msg;}
   nextDraw=0;
}
// Diagnostic reads only. Do not replace batch[] or disturb the active request.
void ReportExposure(string label){
   if(!LockedAccount()) return;
   int n=PositionsTotal();
   for(int i=0;i<n;i++){
      ulong t=PositionGetTicket(i);
      if(!t){Print("BCG ",label," position list changed, inspect Trade");continue;}
      long id=PositionGetInteger(POSITION_IDENTIFIER);
      double lots=0;
      bool known=PositionGetDouble(POSITION_VOLUME,lots);
      Print("BCG ",label," ticket=",t," id=",id," symbol=",PositionGetString(POSITION_SYMBOL),
            " remaining=",known?Amount(lots):"UNKNOWN");
   }
}
void StopGuard(string reason,bool fault=false){
   confirmUntil=0;
   if(busy){
      Print("BCG INCOMPLETE cycle=",cycle," reason=",reason," unresolved=",waiting," request=",requestId);
      for(int i=indexNow;i<ArraySize(batch);i++)
         Print("BCG outstanding candidate ",batch[i].ticket," id=",batch[i].id);
      ReportExposure("STILL_OPEN");
      for(int k=0;k<ArraySize(rejected);k++)
         Print("BCG INCOMPLETE ticket=",rejected[k].ticket," id=",rejected[k].id,
               " remaining_at_failure=",rejected[k].remaining>=0?Amount(rejected[k].remaining):"UNKNOWN",
               " reason=",rejected[k].reason);
      fault=true;
   }
   if(fault){
      blocked=true;lastResult=reason;
      if(waiting) reviewUntil=GetTickCount64()+30000;
   }else if(!blocked) lastResult=reason;
   CancelOwned();
   ClearUI();
   completed=false;lateExposure=false;stopping=false;
   armed=false; busy=false; preview=false; paused=false;
   Status((fault?"FAULT / REVIEW ":"DISARMED ")+reason);
}
bool Snapshot(bool capture=true){
   positiveDigits="0";negativeDigits="0";moneyScale=0;
   ResetLastError();
   int n=PositionsTotal();
   if(n<0 || GetLastError()!=0) return false;
   if(capture && ArrayResize(batch,n)!=n) return false;
   for(int i=0;i<n;i++){
      ulong t=PositionGetTicket(i);
      long id=0;
      double p=0,s=0;
      if(!t || !PositionGetInteger(POSITION_IDENTIFIER,id) || id<=0 ||
         !PositionGetDouble(POSITION_PROFIT,p) || !PositionGetDouble(POSITION_SWAP,s)) return false;
      if(capture){batch[i].ticket=t; batch[i].id=(ulong)id;}
      if(!AddMoney(p) || !AddMoney(s)) return false;
   }
   ResetLastError();
   if(n!=PositionsTotal() || GetLastError()!=0) return false;
   vsZero=CompareSides();
   basketText=BasketAmount();
   if(capture){
      if(!AddMoney(-Limit())) return false;
      vsLimit=CompareSides();
      for(int i=0;i<n;i++){
         if(PositionGetTicket(i)!=batch[i].ticket) return false;
         for(int j=0;j<i;j++) if(batch[j].ticket==batch[i].ticket || batch[j].id==batch[i].id) return false;
      }
   }
   return true;
}
// Use the exact timer sample and window verdict that selected the decision.
void Audit(long utc,bool opened,int count,bool known,string decision){
   string state=opened?"OPEN":"CLOSED";
   if(lastDecision==decision && lastWindow==state) return;
   string eventName=lastDecision==""?"MONITORING_STARTED":
                    (lastWindow!=state?"WINDOW_CHANGED":"DECISION_CHANGED");
   lastDecision=decision;
   lastWindow=state;
   Print("BCG ",DryRun?"DRY":"EXEC",
         " UTC=",TimeToString((datetime)utc,TIME_SECONDS),
         " IST=",TimeToString((datetime)IST(utc),TIME_SECONDS),
         " window=",state," mode=",live?"LIVE":"DEMO",
         " currency=",AccountInfoString(ACCOUNT_CURRENCY),
         " positions=",count," basket=",known?basketText:"UNAVAILABLE",
         " threshold=",Amount(Limit())," rule=",RuleName()," decision=",decision,
         " event=",eventName," IST_date=",TimeToString((datetime)IST(utc),TIME_DATE));
}
// The UI adapter recognizes only a native English Tools > Options menu,
// a new owned modal Options dialog, and its visible, two-state checkbox.
// It never searches the desktop or sends an Algo toggle command.
bool DllOK(){
   // TERMINAL_DLLS_ALLOWED is a default. Use the running program's permission.
   return MQLInfoInteger(MQL_DLLS_ALLOWED)!=0;
}
bool Own(long h){
   if(h==0 || h==65535 || !IsWindow(h)) return false;
   uint pid[1];
   uint tid=GetWindowThreadProcessId(h,pid);
   return tid!=0 && pid[0]==processId;
}
bool Bound(){
   return DllOK() && processId!=0 && GetCurrentProcessId()==processId &&
      ChartGetInteger(0,CHART_WINDOW_HANDLE)==chartWindow && Own(chartWindow) && Own(mainWindow) &&
      GetAncestor(chartWindow,2)==mainWindow; // GA_ROOT
}
string ClassOf(long h){
   ushort buf[64];
   int n=GetClassNameW(h,buf,64);
   if(n<1 || n>=63) return "";
   return ShortArrayToString(buf,0,n);
}
string Plain(string s){
   int pos=StringFind(s,"\t");
   if(pos>=0) s=StringSubstr(s,0,pos);
   StringReplace(s,"&","");
   StringTrimLeft(s);
   StringTrimRight(s);
   return s;
}
string Caption(long h){
   if(!Own(h)) return "";
   uchar buf[160];
   long answer[1];
   // WM_GETTEXT, SMTO_ABORTIFHUNG | SMTO_ERRORONEXIT. English labels only.
   if(!SendMessageTimeoutA(h,13,160,buf,34,120,answer) || answer[0]<=0 || answer[0]>=159) return "";
   return Plain(CharArrayToString(buf,0,(int)answer[0],CP_ACP));
}
string MenuText(long m,int i){
   ushort buf[128];
   int n=GetMenuStringW(m,(uint)i,buf,128,1024); // MF_BYPOSITION
   if(n<1 || n>=127) return "";
   return Plain(ShortArrayToString(buf,0,n));
}
int OptionsCommand(){
   if(!Bound() || !IsWindowEnabled(mainWindow) || GetLastActivePopup(mainWindow)!=mainWindow) return 0;
   long menu=GetMenu(mainWindow),toolsMenu=0;
   if(!menu) return 0;
   int n=GetMenuItemCount(menu);
   if(n<1 || n>64) return 0;
   for(int i=0;i<n;i++){
      if(MenuText(menu,i)!="Tools") continue;
      if(toolsMenu || (GetMenuState(menu,(uint)i,1024)&3)!=0) return 0;
      toolsMenu=GetSubMenu(menu,i);
      if(!toolsMenu) return 0;
   }
   if(!toolsMenu) return 0;
   int count=GetMenuItemCount(toolsMenu),found=0;
   if(count<1 || count>128) return 0;
   for(int j=0;j<count;j++){
      string label=MenuText(toolsMenu,j);
      if(label!="Options" && label!="Options..." && label!="Options…") continue;
      uint cmd=GetMenuItemID(toolsMenu,j);
      if(found || cmd<1 || cmd>=65535 || GetSubMenu(toolsMenu,j)!=0 ||
         (GetMenuState(toolsMenu,(uint)j,1024)&3)!=0) return 0;
      found=(int)cmd;
   }
   return found;
}
bool Pin(){
   if(DryRun || !DllOK() || MQLInfoInteger(MQL_TESTER) || !TerminalInfoInteger(TERMINAL_X64)) return false;
   processId=GetCurrentProcessId();
   chartWindow=ChartGetInteger(0,CHART_WINDOW_HANDLE);
   mainWindow=GetAncestor(chartWindow,2);
   optionsId=OptionsCommand();
   return optionsId>0;
}
long Deliver(long h,uint msg,long wp,long lp){
   if(DryRun || !DllOK() || !Own(h)) return -1;
   bool saving=(msg==273 && wp==1);
   if(msg==241 || saving){
      if(!stopping || preflight || committed || !Modal(dialog) || !SwitchBox(checkBox)) return -1;
      if(saving){
         if(h!=dialog || !DialogButton(dialog,lp,1,"OK") || Deliver(checkBox,240,0,0)!=0) return -1;
      }else if(h!=checkBox || wp!=0 || Deliver(checkBox,240,0,0)!=1) return -1;
      if(!MayStop() || GetTickCount64()>=uiDeadline || !VerifiedFlat()) return -1;
      if(saving) committed=true; // Even a timeout here may have applied the change.
   }
   long answer[1];
   if(!SendMessageTimeoutW(h,msg,wp,lp,34,180,answer)) return -1;
   return answer[0];
}
bool Modal(long d){
   return Bound() && Own(d) && GetLastActivePopup(mainWindow)==d && GetWindow(d,4)==mainWindow &&
      !IsWindowEnabled(mainWindow) && IsWindowVisible(d) && IsWindowEnabled(d) &&
      ClassOf(d)=="#32770" && Caption(d)=="Options";
}
bool DialogButton(long d,long h,int id,string label){
   if(!Own(h) || !IsWindowVisible(h) || !IsWindowEnabled(h) || GetAncestor(h,2)!=d ||
      GetDlgItem(d,id)!=h || GetDlgCtrlID(h)!=id || ClassOf(h)!="Button") return false;
   int type=GetWindowLongW(h,-16)&15;
   return (type==0 || type==1) && Caption(h)==label;
}
bool SwitchBox(long h){
   if(!Own(h) || !IsWindowVisible(h) || !IsWindowEnabled(h) || GetAncestor(h,2)!=dialog ||
      ClassOf(h)!="Button") return false;
   int type=GetWindowLongW(h,-16)&15;
   return (type==2 || type==3) && Caption(h)=="Allow algorithmic trading";
}
bool WalkControls(long parent,int depth){
   if(depth>7) return false;
   long child=0;
   while(visited<=192){
      child=FindWindowExW(parent,child,0,0);
      if(child==0) return true;
      visited++;
      if(visited>192 || GetTickCount64()>=uiDeadline || !Own(child)) return false;
      if(!IsWindowVisible(child)) continue;
      if(ClassOf(child)=="SysTabControl32"){
         // Only one visible standard tab strip is supported.
         if(tabControl!=0) return false;
         tabControl=child;
      }
      if(SwitchBox(child)){
         if(checkBox!=0) return false;
         checkBox=child;
      }
      if(!WalkControls(child,depth+1)) return false;
   }
   return false;
}
void ResetDialog(){
   dialog=0;checkBox=0;uiDeadline=0;settleUntil=0;
   tabControl=0;sheetTab=0;tabCount=0;tabIndex=-1;originalTab=-1;scanned=0;
   committed=false;returnToBatch=false;
}
bool TabBound(long d,long tab){
   // PSM_GETTABCONTROL. Never use TCM_SETCURSEL, which can leave the
   // selected tab and actual property page out of sync.
   return Modal(d) && Own(tab) && IsChild(d,tab) && IsWindowVisible(tab) &&
          IsWindowEnabled(tab) && ClassOf(tab)=="SysTabControl32" &&
          Deliver(d,1140,0,0)==tab;
}
bool SelectPage(long d,int index){
   // PSM_SETCURSEL by index, TCM_GETCURSEL readback. No focus or hotkeys.
   if(index<0 || index>=tabCount || !TabBound(d,sheetTab) ||
      GetTickCount64()>=uiDeadline) return false;
   if(Deliver(d,1125,index,0)!=1 || !TabBound(d,sheetTab) ||
      Deliver(sheetTab,4875,0,0)!=index) return false;
   tabIndex=index;
   settleUntil=GetTickCount64()+100;
   return true;
}
// Returns 1 for a verified switch, 0 for a pending view, -1 on ambiguity.
// The visible-checkbox path also supports a plain dialog without a tab strip.
int LocateSwitch(long d){
   if(GetTickCount64()<settleUntil) return 0;
   checkBox=0;tabControl=0;visited=0;
   if(!WalkControls(d,0)) return -1;
   if(!tabControl){
      if(sheetTab!=0) return -1;
      return checkBox!=0 && SwitchBox(checkBox)?1:0;
   }
   if(!TabBound(d,tabControl)){
      // Non-property-sheet host. Never issue page selection to this dialog.
      if(sheetTab!=0) return -1;
      return checkBox!=0 && SwitchBox(checkBox)?1:0;
   }
   long count=Deliver(tabControl,4868,0,0); // TCM_GETITEMCOUNT
   long current=Deliver(tabControl,4875,0,0);
   if(count<1 || count>24 || current<0 || current>=count) return -1;
   if(!sheetTab){
      sheetTab=tabControl;tabCount=(int)count;tabIndex=(int)current;originalTab=tabIndex;
   }
   if(tabControl!=sheetTab || count!=tabCount || current!=tabIndex) return -1;
   long page=Deliver(d,1142,0,0); // PSM_GETCURRENTPAGEHWND
   if(!Own(page) || !IsChild(d,page) || !IsWindowVisible(page) ||
      !IsWindowEnabled(page) || ClassOf(page)!="#32770") return 0;
   if(checkBox!=0){
      if(!IsChild(page,checkBox) || !SwitchBox(checkBox)) return -1;
      preferredTab=tabIndex;
      return 1;
   }
   if(tabCount==1) return 0;
   // Allow lazy creation on the previously proven page before scanning elsewhere.
   if(!preflight && preferredTab==tabIndex && GetTickCount64()+5500<uiDeadline) return 0;
   // Try the page proven during arming first. Re-scan on subsequent ticks
   // in case page creation or control visibility is delayed.
   int next=(tabIndex+1)%tabCount;
   if(scanned==0 && preferredTab>=0 && preferredTab<tabCount && preferredTab!=tabIndex) next=preferredTab;
   scanned++;
   if(!SelectPage(d,next)) return -1;
   return 0;
}
bool CancelOptions(){
   long d=dialog;
   if(DryRun || !d || committed || !DllOK() || !Modal(d)) return false;
   long cancel=GetDlgItem(d,2);
   if(!DialogButton(d,cancel,2,"Cancel") || Deliver(d,273,2,cancel)<0) return false;
   dialog=0;
   return true;
}
void CancelOwned(){
   // Only dismiss our identified, still-uncommitted dialog by its verified IDCANCEL.
   if(dialog!=0 && !committed && !CancelOptions())
      Print("BCG could not confirm Options cancellation. Inspect the terminal.");
   dialog=0;
}
bool FlatGate(){
   if(DryRun || !busy || waiting || ArraySize(rejected)>0 || !ValidSession() || !Bound() ||
      !TerminalInfoInteger(TERMINAL_CONNECTED) || !VerifiedFlat()) return false;
   long utc=UTCNow();
   return sessionDay==DayIST(utc) && Window(utc);
}
bool MayStop(){
   return Permissions() && FlatGate();
}
void ClearUI(){
   ResetDialog();stopping=false;preflight=false;preflightClosing=false;preferredTab=-1;menuWait=0;
   mainWindow=0;chartWindow=0;processId=0;optionsId=0;
}
void ResetCycle(){
   ClearUI();
   busy=false;armed=false;waiting=false;ambiguous=false;preview=false;paused=false;
   attempts=0;indexNow=0;passes=0;nextSend=0;requestId=0;orderId=0;sentAt=0;
   beforeLots=0;confirmedLots=0;serverClosed=false;conflictingReply=false;confirmUntil=0;nextSample=0;lastWindow="";lastDecision="";
   reviewUntil=0;resolved=0;attemptCount=0;menuWait=0;
   ArrayResize(rejected,0);
   ArrayResize(batch,0);cycle="";sessionDay=0;
}
void Arm(bool real){
   if(armed || blocked || preflight) return;
   live=real;
   if(!Identity() || !Permissions() || ReviewPending()){
      StopGuard("identity, review, rule or permissions denied");return;
   }
   if(live && (confirmUntil==0 || GetTickCount64()>confirmUntil)){StopGuard("confirm expired");return;}
   ResetCycle();
   if(!DryRun && !Pin()){StopGuard("OFF unavailable: check DLL permission, docked chart and Tools > Options",true);return;}
   sessionDay=DayIST(UTCNow());
   if(!Identity() || !Permissions() || IsStopped()){StopGuard("session changed during arming");return;}
   completed=false;lateExposure=false;
   if(!DryRun){
      preflight=true;uiDeadline=GetTickCount64()+6000;
      Status("CHECKING OPTIONS - read only, not armed");
      if(!PostMessageW(mainWindow,273,optionsId,0)) StopGuard("preflight Options request failed",true);
      return;
   }
   FinishArm();
}
void FinishArm(){
   if(!Identity() || !Permissions() || ReviewPending() || IsStopped() || sessionDay!=DayIST(UTCNow())){
      StopGuard("session changed before arming");return;
   }
   generation++;
   cycle=(string)ChartID()+"-"+(string)GetMicrosecondCount()+"-"+(string)GetTickCount64()+"-"+(string)generation;
   armed=true;completed=false;
   Status((DryRun?"DRY ":"EXEC ")+(live?"LIVE ":"DEMO ")+"armed "+Settings()+" rule="+RuleName()+
          " scope="+Scope()+" start=4:15 PM IST continuous="+(ContinuousDailyMonitoring?"yes":"no"));
}
// Execution arming requires a read-only probe. Only select pages, read
// control state and cancel. Never send BM_SETCHECK or IDOK here.
void CheckPreflight(){
   if(GetTickCount64()>=uiDeadline || !Bound() || !Identity() || !Permissions() ||
      IsStopped() || sessionDay!=DayIST(UTCNow())){
      StopGuard("preflight timed out or authorization changed, check Options",true);return;
   }
   if(preflightClosing){
      if(!IsWindowEnabled(mainWindow) || GetLastActivePopup(mainWindow)!=mainWindow) return;
      if(OptionsCommand()!=optionsId){StopGuard("preflight menu changed",true);return;}
      preflight=false;preflightClosing=false;ResetDialog();
      Print("BCG preflight verified checked switch, OK and Cancel, page=",preferredTab);
      FinishArm();return;
   }
   long d=GetLastActivePopup(mainWindow);
   if(!d || d==mainWindow || !Modal(d)) return;
   if(dialog && dialog!=d){StopGuard("preflight dialog changed",true);return;}
   dialog=d;
   if(!DialogButton(d,GetDlgItem(d,1),1,"OK") ||
      !DialogButton(d,GetDlgItem(d,2),2,"Cancel")) return;
   int found=LocateSwitch(d);
   if(found==0) return;
   if(found<0 || Deliver(checkBox,240,0,0)!=1 || !Modal(d) ||
      !SwitchBox(checkBox) || AlgoState()!=1 || GetTickCount64()>=uiDeadline){
      StopGuard("preflight cannot verify checked Expert Advisors control",true);return;
   }
   if(sheetTab && tabIndex!=originalTab && !SelectPage(d,originalTab)){
      StopGuard("preflight page restore failed",true);return;
   }
   if(!CancelOptions()){StopGuard("preflight Cancel unverified",true);return;}
   preflightClosing=true;
}
// Dashboard objects are owned by this chart only.
bool Box(string id,string title,int x,int y,int w,int h,color fill,int font){
   string k=prefix+id;
   if(!ObjectCreate(0,k,OBJ_BUTTON,0,0,0)) return false;
   ObjectSetInteger(0,k,OBJPROP_XDISTANCE,x);
   ObjectSetInteger(0,k,OBJPROP_YDISTANCE,y);
   ObjectSetInteger(0,k,OBJPROP_XSIZE,w);
   ObjectSetInteger(0,k,OBJPROP_YSIZE,h);
   ObjectSetInteger(0,k,OBJPROP_COLOR,clrWhite);
   ObjectSetInteger(0,k,OBJPROP_BGCOLOR,fill);
   ObjectSetInteger(0,k,OBJPROP_BORDER_COLOR,clrSlateGray);
   ObjectSetInteger(0,k,OBJPROP_FONTSIZE,font);
   ObjectSetInteger(0,k,OBJPROP_ZORDER,10);
   return ObjectSetString(0,k,OBJPROP_TEXT,title);
}
bool Layout(){
   int width=(int)ChartGetInteger(0,CHART_WIDTH_IN_PIXELS);
   int height=(int)ChartGetInteger(0,CHART_HEIGHT_IN_PIXELS);
   int w=(int)MathMax(160,MathMin(520,width-18));
   int cols=w>=460?4:(w>=224?2:1);
   int row=(int)MathMax(14,MathMin(23,(height-22-4*(4/cols))/(14+4/cols)));
   int dpi=(int)MathMax(96,TerminalInfoInteger(TERMINAL_SCREEN_DPI));
   int font=(int)MathMax(6,MathMin(11,MathMin((row-3)*65/dpi,(w-14)*100/(30*dpi))));
   maxChars=(int)MathMax(16,(w-14)*100/(font*dpi));
   ObjectsDeleteAll(0,prefix);
   string k=prefix+"panel";
   if(!ObjectCreate(0,k,OBJ_RECTANGLE_LABEL,0,0,0)) return false;
   ObjectSetInteger(0,k,OBJPROP_XDISTANCE,6);
   ObjectSetInteger(0,k,OBJPROP_YDISTANCE,6);
   ObjectSetInteger(0,k,OBJPROP_XSIZE,w+4);
   ObjectSetInteger(0,k,OBJPROP_YSIZE,14*row+(row+4)*(4/cols)+10);
   ObjectSetInteger(0,k,OBJPROP_BGCOLOR,C'16,27,42');
   ObjectSetInteger(0,k,OBJPROP_BORDER_TYPE,BORDER_FLAT);
   for(int i=0;i<14;i++){
      string line=prefix+"r"+(string)i;
      if(!ObjectCreate(0,line,OBJ_LABEL,0,0,0)) return false;
      ObjectSetInteger(0,line,OBJPROP_XDISTANCE,14);
      ObjectSetInteger(0,line,OBJPROP_YDISTANCE,10+i*row+(i>=2?(row+4)*(4/cols):0));
      ObjectSetInteger(0,line,OBJPROP_FONTSIZE,font);
      ObjectSetInteger(0,line,OBJPROP_COLOR,clrWhite);
      ObjectSetString(0,line,OBJPROP_FONT,"Consolas");
   }
   int step=w/cols,y=10+2*row,bh=row+4;
   int bf=(int)MathMax(5,MathMin(font,(step-6)*85/(12*dpi)));
   return Box("demo","ARM DEMO",9,y,step-3,bh-2,clrTeal,bf) &&
          Box("live","ARM LIVE",9+step*(1%cols),y+bh*(1/cols),step-3,bh-2,clrDarkSlateBlue,bf) &&
          Box("confirm","CONFIRM LIVE",9+step*(2%cols),y+bh*(2/cols),step-3,bh-2,clrDarkSlateBlue,bf) &&
          Box("off","DISARM",9+step*(3%cols),y+bh*(3/cols),step-3,bh-2,clrFireBrick,bf);
}
void Row(int i,string text,color ink=clrWhite){
   string k=prefix+"r"+(string)i;
   if(StringLen(text)>maxChars) text=StringSubstr(text,0,maxChars-3)+"...";
   ObjectSetInteger(0,k,OBJPROP_COLOR,ink);
   ObjectSetString(0,k,OBJPROP_TEXT,text);
}
string State(){
   if(blocked) return "FAULT - REVIEW REQUIRED";
   if(lateExposure) return "EXPOSURE AFTER OFF - REVIEW";
   if(preflight) return "CHECKING OPTIONS - DISARMED";
   if(menuWait!=0) return "WAITING FOR OPTIONS MENU";
   if(confirmUntil!=0) return "CONFIRM LIVE WITHIN 15s";
   if(completed){
      if(AlgoState()==0 && VerifiedFlat()) return "COMPLETED - ALGO OFF";
      return "DISARMED - LAST CYCLE DONE";
   }
   if(!armed) return "DISARMED";
   if(stopping) return "DISABLING ALGO TRADING";
   if(paused) return "PAUSED";
   if(busy) return waiting?"VERIFYING CLOSURE":"CLOSING POSITIONS";
   if(lastDecision=="WAITING_FOR_IST_WINDOW") return "WAITING FOR 4:15 PM IST";
   if(lastDecision=="NO_POSITIONS") return "NO OPEN POSITIONS";
   if(lastDecision=="BELOW_THRESHOLD" || lastDecision=="INSIDE_WAIT_RANGE") return "WAITING FOR EXIT RULE";
   if(preview) return "DRY RUN TRIGGERED";
   return "MONITORING";
}
void Draw(){
   long utc=UTCNow(),mode=AccountInfoInteger(ACCOUNT_TRADE_MODE);
   bool real=mode==ACCOUNT_TRADE_MODE_REAL;
   string actual=AccountInfoString(ACCOUNT_CURRENCY);
   string profile=real?"LIVE":(mode==ACCOUNT_TRADE_MODE_DEMO?"DEMO":"UNSUPPORTED");
   bool valid=Snapshot(false);
   Row(0,"BasketCloseGuard 2.02",clrDeepSkyBlue);
   Row(1,State(),(blocked || lateExposure)?clrSalmon:(completed?clrLimeGreen:clrGold));
   Row(2,profile+" "+actual+(DryRun?"  DRY":"  EXEC")+(armed?"  ARMED":"  DISARMED"));
   Row(3,RuleName(),clrDeepSkyBlue);
   Row(4,"Limit "+Amount(real?LiveThreshold:DemoUSDThreshold)+" "+(real?(LiveCurrency==USC?"USC":"USD"):"USD"));
   Row(5,"Open "+(string)PositionsTotal()+"   P/L "+(valid?basketText:"N/A"),valid && vsZero>=0?clrAquamarine:clrSalmon);
   Row(6,"UTC "+TimeToString((datetime)utc,TIME_SECONDS)+"  IST "+TimeToString((datetime)IST(utc),TIME_SECONDS));
   Row(7,"Start 4:15 PM IST  "+(Window(utc)?"OPEN":"CLOSED"),Window(utc)?clrAquamarine:clrGold);
   int algo=AlgoState();
   Row(8,"Algo "+(algo==1?"ON":(algo==0?"OFF":"UNKNOWN"))+"   Continuous "+(ContinuousDailyMonitoring?"ON":"OFF"));
   Row(9,"DLL "+(DllOK()?"OK":"OFF")+"  "+Scope(),IncludeNewPositions?clrGold:clrSilver);
   Row(10,"Pass "+(string)passes+"   Seen "+(string)indexNow+"/"+(string)ArraySize(batch)+"   Sent "+(string)attemptCount);
   Row(11,confirmUntil!=0?"LIVE "+(string)LiveLogin:"Last result",clrDeepSkyBlue);
   Row(12,confirmUntil!=0?LiveServer:lastResult,(blocked || lateExposure)?clrSalmon:(completed?clrLimeGreen:clrWhite));
   string footer=blocked?"Review Experts and journal":(armed?"Session "+(string)generation:"Manual arm required");
   if((completed || lateExposure) && verifiedAt>0) footer="OFF verified "+Stamp(IST(verifiedAt))+" IST";
   Row(13,confirmUntil!=0?Settings():footer,clrSilver);
   ChartRedraw();
}
// End dashboard
int OnInit(){
   ResetCycle();
   completed=false;lateExposure=false;verifiedAt=0;
   blocked=false;nextDraw=0;displayedState="";lastResult="No execution yet";
   if(MinCloseIntervalMs<50 || MinCloseIntervalMs>60000) return INIT_PARAMETERS_INCORRECT;
   live=false;requestId=0;orderId=0;ambiguous=false;
   preview=false;paused=false;lastStatus="";cycle="";
   lockFile=FileOpen("BCG.exclusive",FILE_READ|FILE_WRITE|FILE_BIN);
   if(lockFile==INVALID_HANDLE){Print("BCG duplicate or lock unavailable");return INIT_FAILED;}
   if(!AcquireShared()){
      Print("BCG shared account lock unavailable. Check login, server, permissions or duplicate instance.");
      return INIT_FAILED;
   }
   if(!Layout() || !EventSetMillisecondTimer(50)) return INIT_FAILED;
   if(ReviewPending()) StopGuard("inspect "+marker+" and Common Files "+sharedMarker,true);
   else StopGuard("manual arm required");
   Draw();return INIT_SUCCEEDED;
}
void OnDeinit(const int reason){
   EventKillTimer();
   if(lockFile!=INVALID_HANDLE){
      StopGuard("unload reason "+(string)reason);
      ObjectsDeleteAll(0,prefix);
      if(sharedLock!=INVALID_HANDLE){FileClose(sharedLock);sharedLock=INVALID_HANDLE;}
      FileClose(lockFile);lockFile=INVALID_HANDLE;
   }
}
void OnChartEvent(const int event,const long &lp,const double &dp,const string &key){
   if(event==CHARTEVENT_CHART_CHANGE){if(!Layout()) StopGuard("dashboard unavailable",true);else Draw();return;}
   if(event!=CHARTEVENT_OBJECT_CLICK || StringFind(key,prefix)!=0) return;
   ObjectSetInteger(0,key,OBJPROP_STATE,false);
   if(key==prefix+"off"){if(!blocked) StopGuard("operator");return;}
   if(armed || blocked || preflight) return;
   if(key==prefix+"demo"){confirmUntil=0;Arm(false);}
   if(key==prefix+"live"){
      live=true;confirmUntil=0;completed=false;lateExposure=false;
      if(!Identity() || !Permissions()){StopGuard("Live denied");return;}
      confirmUntil=GetTickCount64()+15000;
      Status((DryRun?"DRY ":"EXEC ")+"LIVE "+Settings()+" "+(string)LiveLogin+" "+LiveServer+
             " rule="+RuleName()+" scope="+Scope()+" - confirm within 15s");
   }
   if(key==prefix+"confirm") Arm(true);
}

bool Temporary(uint code){
   return code==TRADE_RETCODE_REQUOTE || code==TRADE_RETCODE_PRICE_CHANGED ||
          code==TRADE_RETCODE_PRICE_OFF || code==TRADE_RETCODE_TOO_MANY_REQUESTS ||
          code==TRADE_RETCODE_REJECT || code==TRADE_RETCODE_INVALID_FILL ||
          code==TRADE_RETCODE_INVALID_CLOSE_VOLUME || code==TRADE_RETCODE_MARKET_CLOSED ||
          code==TRADE_RETCODE_FROZEN || code==TRADE_RETCODE_INVALID_PRICE ||
          code==TRADE_RETCODE_INVALID_VOLUME;
}
bool AuthorizationDenied(uint code){
   return code==TRADE_RETCODE_CLIENT_DISABLES_AT || code==TRADE_RETCODE_SERVER_DISABLES_AT ||
          code==TRADE_RETCODE_TRADE_DISABLED;
}
// Skip a failed identity only after a proven local failure, refusal or
// reconciled residual. Never bypass an unresolved or conflicting request.
bool Quarantined(ulong ticket,ulong id){
   for(int i=0;i<ArraySize(rejected);i++)
      if(rejected[i].ticket==ticket || rejected[i].id==id) return true;
   return false;
}
void Quarantine(string reason){
   if(!busy || waiting || ambiguous || conflictingReply || !Identity() || indexNow>=ArraySize(batch)){
      StopGuard("unsafe ticket isolation",true);return;
   }
   ulong t=batch[indexNow].ticket;
   double remaining=-1;
   if(PositionSelectByTicket(t)){
      if((ulong)PositionGetInteger(POSITION_IDENTIFIER)!=batch[indexNow].id){
         StopGuard("identifier changed at ticket isolation",true);return;
      }
      double lots=0;
      if(PositionGetDouble(POSITION_VOLUME,lots) && MathIsValidNumber(lots) && lots>0) remaining=lots;
   }
   int n=ArraySize(rejected);
   if(ArrayResize(rejected,n+1)!=n+1){StopGuard("cannot record failed ticket",true);return;}
   rejected[n].ticket=t;rejected[n].id=batch[indexNow].id;
   rejected[n].remaining=remaining;rejected[n].reason=reason;
   Print("BCG QUARANTINED cycle=",cycle," ticket=",t," id=",rejected[n].id,
         " remaining=",remaining>=0?Amount(remaining):"UNKNOWN"," reason=",reason,
         " attempts=",attempts," continuing other tickets, OFF prohibited");
   lastResult="Failed ticket "+(string)t+" - review";
   indexNow++;attempts=0;
}
void LocalFailure(string reason){
   Print("BCG local failure ticket=",batch[indexNow].ticket," reason=",reason," attempt=",attempts);
   if(attempts>=4) Quarantine(reason);
}
void Result(uint code,ulong order,double filled,ulong deal){
   if(conflictingReply || (orderId!=0 && order!=0 && order!=orderId)){
      conflictingReply=true;
      Print("BCG hold conflicting evidence request=",requestId);return;
   }
   if(AuthorizationDenied(code)){
      if(busy) StopGuard("trade authorization denied",true);
      return;
   }
   if(code==TRADE_RETCODE_POSITION_CLOSED){
      // The server says this ticket is already closed. Do not resubmit on a stale local view.
      serverClosed=true;ambiguous=false;return;
   }
   if(Temporary(code)){
      if(orderId!=0 || order!=0 || deal!=0 || filled!=0){
         conflictingReply=true;
         Print("BCG conflicting rejection evidence, holding request=",requestId);
         return;
      }
      ambiguous=false;
      waiting=false;
      if(busy && attempts>=4){
         Quarantine("REJECTED_"+IntegerToString((long)code));
         if(code==TRADE_RETCODE_TOO_MANY_REQUESTS) nextSend=GetTickCount64()+8000;
         return;
      }
      ulong delayMs=(ulong)(code==TRADE_RETCODE_TOO_MANY_REQUESTS?2000:500)*(ulong)attempts;
      if(GetTickCount64()+delayMs>nextSend) nextSend=GetTickCount64()+delayMs;
      return;
   }
   if(code==TRADE_RETCODE_DONE || code==TRADE_RETCODE_DONE_PARTIAL){
      ambiguous=false;orderId=order;confirmedLots=filled;return;
   }
   if(code==TRADE_RETCODE_PLACED && order>0) orderId=order;
   // Unknown outcome. Only a correlated conclusive response may release the hold.
   ambiguous=true;
   Print("BCG holding request ",requestId," retcode=",code);
}
void OnTradeTransaction(const MqlTradeTransaction &tx,const MqlTradeRequest &req,const MqlTradeResult &res){
   if(tx.type!=TRADE_TRANSACTION_REQUEST || (!busy && (!blocked || !reviewUntil)) ||
      !waiting || !ambiguous || !requestId || !Identity() ||
      res.request_id!=requestId || req.position!=batch[indexNow].ticket || req.comment!= "BCG exit") return;
   Print("BCG correlated response ",requestId," code=",res.retcode);
   Result(res.retcode,res.order,res.volume,res.deal);
   if(!busy && !waiting){reviewUntil=0;Print("BCG late rejection, review lock retained");}
}
bool FinalOrder(){
   if(!orderId || OrderSelect(orderId) || !HistoryOrderSelect(orderId)) return false;
   long st=HistoryOrderGetInteger(orderId,ORDER_STATE);
   return HistoryOrderGetInteger(orderId,ORDER_POSITION_ID)==(long)batch[indexNow].id &&
          (st==ORDER_STATE_FILLED || st==ORDER_STATE_CANCELED || st==ORDER_STATE_EXPIRED);
}
void NextItem(){
   indexNow++;resolved++;attempts=0;waiting=false;ambiguous=false;conflictingReply=false;
}
// Volume tolerance is for lot reconciliation only, never for basket P/L.
bool ProvenResidual(double left){
   return confirmedLots>0 && left>0 && left<beforeLots &&
          MathAbs(beforeLots-left-confirmedLots)<=1e-9;
}
void Reconcile(){
   ulong t=batch[indexNow].ticket;
   if(conflictingReply){
      if(GetTickCount64()-sentAt>=30000) StopGuard("conflicting request "+(string)t,true);
      return;
   }
   if(serverClosed && !PositionSelectByTicket(t)){NextItem();return;}
   if(FinalOrder() && (!ambiguous || HistoryOrderGetInteger(orderId,ORDER_STATE)==ORDER_STATE_FILLED)){
      if(!PositionSelectByTicket(t)){
         Print("BCG verified ticket=",t," order=",orderId," absent");
         NextItem();return;
      }
      if((ulong)PositionGetInteger(POSITION_IDENTIFIER)!=batch[indexNow].id){
         StopGuard("identifier changed",true);return;
      }
      double left=PositionGetDouble(POSITION_VOLUME);
      if(ProvenResidual(left)){
         Print("BCG partial ",t," residual=",left);
         waiting=false;ambiguous=false;
         if(attempts>=4) Quarantine("PARTIAL_RESIDUAL");
         return;
      }
      // Unchanged local volume may still be catching up to history.
      // A different reduction is conflicting evidence, never a retry.
      if(left>0 && left<beforeLots && confirmedLots>0){
         conflictingReply=true;
         Print("BCG conflicting residual ticket=",t," before=",beforeLots,
               " remaining=",left," confirmed=",confirmedLots);
      }
   }
   if(GetTickCount64()-sentAt>=30000) StopGuard("unresolved ticket "+(string)t,true);
}
void Submit(){
   ulong t=batch[indexNow].ticket;
   if(!PositionSelectByTicket(t)){NextItem();return;}
   if((ulong)PositionGetInteger(POSITION_IDENTIFIER)!=batch[indexNow].id){
      StopGuard("stale ticket",true);return;
   }
   // All ordinary attempts conclude in LocalFailure, Result or Reconcile.
   if(attempts>=4){StopGuard("unclassified attempt state",true);return;}
   attempts++;
   nextSend=GetTickCount64()+MinCloseIntervalMs;
   MqlTradeRequest q={};
   MqlTradeResult r={};
   q.action=TRADE_ACTION_DEAL;q.position=t;q.symbol=PositionGetString(POSITION_SYMBOL);
   q.comment="BCG exit";q.deviation=20;
   long side=PositionGetInteger(POSITION_TYPE);
   if(side!=POSITION_TYPE_BUY && side!=POSITION_TYPE_SELL){StopGuard("unknown side",true);return;}
   q.type=(side==POSITION_TYPE_BUY)?ORDER_TYPE_SELL:ORDER_TYPE_BUY;
   long flags=0,execution=0;
   MqlTick tick;
   if(!SymbolInfoInteger(q.symbol,SYMBOL_FILLING_MODE,flags) ||
      !SymbolInfoInteger(q.symbol,SYMBOL_TRADE_EXEMODE,execution) || !SymbolInfoTick(q.symbol,tick)){
      LocalFailure("QUOTE_UNAVAILABLE");return;
   }
   if((flags & SYMBOL_FILLING_IOC)!=0) q.type_filling=ORDER_FILLING_IOC;
   else if((flags & SYMBOL_FILLING_FOK)!=0 || execution==SYMBOL_TRADE_EXECUTION_INSTANT ||
           execution==SYMBOL_TRADE_EXECUTION_REQUEST) q.type_filling=ORDER_FILLING_FOK;
   else {LocalFailure("NO_IOC_OR_FOK");return;}
   q.price=(side==POSITION_TYPE_BUY)?tick.bid:tick.ask;
   if(!PositionSelectByTicket(t)){NextItem();return;}
   if((ulong)PositionGetInteger(POSITION_IDENTIFIER)!=batch[indexNow].id ||
      PositionGetInteger(POSITION_TYPE)!=side || PositionGetString(POSITION_SYMBOL)!=q.symbol){
      StopGuard("ticket changed during quote lookup",true);return;
   }
   beforeLots=PositionGetDouble(POSITION_VOLUME);
   q.volume=beforeLots;
   if(!MathIsValidNumber(q.price) || q.price<=0){LocalFailure("INVALID_PRICE");return;}
   if(!MathIsValidNumber(q.volume) || q.volume<=0){LocalFailure("INVALID_VOLUME");return;}
   if(!MaySend()){attempts--;return;}
   bool ok=OrderSendAsync(q,r);
   attemptCount++;
   orderId=0;confirmedLots=0;serverClosed=false;conflictingReply=false;
   nextSend=GetTickCount64()+MinCloseIntervalMs;
   sentAt=GetTickCount64();requestId=r.request_id;waiting=true;ambiguous=true;
   Print("BCG close ",t," id=",batch[indexNow].id," volume=",beforeLots," attempt=",attempts,
         " sent=",ok," retcode=",r.retcode," order=",r.order," request=",requestId," ",r.comment);
   // One request in flight. A local send is not a fill.
   if(!ok && (Temporary(r.retcode) || AuthorizationDenied(r.retcode))) Result(r.retcode,r.order,r.volume,r.deal);
   else if(!ok || requestId==0) Print("BCG unconfirmed dispatch - holding ",t);
}
bool Journal(string name,int scope){
   int f=FileOpen(name,FILE_WRITE|FILE_TXT|scope);
   if(f==INVALID_HANDLE) return false;
   bool ok=FileWrite(f,cycle," ",lockServer)>0;
   FileFlush(f);FileClose(f);
   return ok && FileIsExist(name,scope);
}
bool Begin(){
   if(DryRun || !Bound() || !Ready() || ReviewPending()) return false;
   Print("BCG cycle=",cycle," review files ",marker," and Common Files ",sharedMarker);
   return Journal(sharedMarker,FILE_COMMON) && Journal(marker,0);
}
// Read-only late response processing after a fault. This never resumes a cycle.
void ReviewResponse(){
   if(!blocked || !waiting || reviewUntil==0) return;
   if(GetTickCount64()>=reviewUntil || !Identity()){
      Print("BCG REVIEW unresolved request=",requestId," ticket=",batch[indexNow].ticket);
      reviewUntil=0;return;
   }
   if(conflictingReply || !TerminalInfoInteger(TERMINAL_CONNECTED)) return;
   bool finalOrder=FinalOrder();
   ulong t=batch[indexNow].ticket;
   bool present=PositionSelectByTicket(t);
   if(present && ((ulong)PositionGetInteger(POSITION_IDENTIFIER)!=batch[indexNow].id ||
      !ProvenResidual(PositionGetDouble(POSITION_VOLUME)))) return;
   if((serverClosed && !present) || (finalOrder &&
       (!ambiguous || HistoryOrderGetInteger(orderId,ORDER_STATE)==ORDER_STATE_FILLED))){
      Print("BCG REVIEW response request=",requestId," ticket=",t," order=",orderId,
            " still open=",present," remaining=",present?PositionGetDouble(POSITION_VOLUME):0.0,
            " review lock retained");
      waiting=false;reviewUntil=0;
   }
}
void CompleteShutdown(){
   if(!FlatGate() || AlgoState()!=0 || !VerifiedFlat() ||
      !IsWindowEnabled(mainWindow) || (dialog!=0 && IsWindow(dialog) && IsWindowVisible(dialog))){
      StopGuard("OFF or final flat state unverified",true);return;
   }
   if(AlgoState()!=0 || !VerifiedFlat()){StopGuard("CRITICAL final state changed",true);return;}
   long checkedAt=UTCNow();
   if(!FileDelete(marker) || !FileDelete(sharedMarker,FILE_COMMON)){
      StopGuard("review marker retained",true);return;
   }
   verifiedAt=checkedAt;
   Print("BCG cycle=",cycle," verified Algo OFF positions=0 outstanding=0 attempts=",attemptCount,
         " reconciled=",resolved," cleanup=",passes," UTC=",Stamp(verifiedAt)," IST=",Stamp(IST(verifiedAt)));
   lastResult="Flat / OFF / "+(string)resolved+" resolved";
   Status("COMPLETED - ALGO OFF");
   ResetCycle();
   completed=true;lateExposure=false;
   WatchCompletion();
}
// Read-only, one warning per completion. Never send, edit the switch or rearm.
void WatchCompletion(){
   if(!completed || !LockedAccount() || !TerminalInfoInteger(TERMINAL_CONNECTED)) return;
   ResetLastError();
   int count=PositionsTotal();
   if(GetLastError()!=0 || count<=0) return;
   completed=false;lateExposure=true;
   long observed=UTCNow();
   lastResult="New exposure - check Trade";
   Print("BCG WARNING EXPOSURE_AFTER_OFF positions=",count," algo=",AlgoState(),
         " verified_UTC=",Stamp(verifiedAt)," verified_IST=",Stamp(IST(verifiedAt)),
         " observed_UTC=",Stamp(observed)," observed_IST=",Stamp(IST(observed)));
   ReportExposure("AFTER_OFF");
   Status("EXPOSURE AFTER OFF - REVIEW");
}
void Shutdown(){
   if(!FlatGate()){StopGuard("unsafe shutdown gate",true);return;}
   Print("BCG cycle=",cycle," confirmed flat positions=0 outstanding=0 UTC=",TimeToString(UTCNow(),TIME_SECONDS));
   if(AlgoState()==0){CompleteShutdown();return;}
   if(optionsId<=0 || OptionsCommand()!=optionsId || !MayStop()){
      StopGuard("OFF unavailable or target changed",true);return;
   }
   ResetDialog();
   stopping=true;
   uiDeadline=GetTickCount64()+6000;
   if(!MayStop() || !PostMessageW(mainWindow,273,optionsId,0)){StopGuard("Options command failed",true);return;}
   Status("DISABLING ALGO TRADING");
}
// The original snapshot is the default authorization boundary. In opt-in
// mode only, a verified cancellation may resume the existing cleanup budget.
// No attempt to resume after an ambiguous commit or a failed cancellation.
void ExposureBeforeCommit(){
   if(committed){StopGuard("CRITICAL exposure at or after OFF commit",true);return;}
   if(!IncludeNewPositions){
      long popup=GetLastActivePopup(mainWindow);
      if(!dialog && popup!=mainWindow && Modal(popup)) dialog=popup;
      StopGuard("SNAPSHOT_ONLY exposure before OFF, inspect remaining tickets",true);
      return;
   }
   if(!Ready() || !Bound() || waiting || GetTickCount64()>=uiDeadline){
      StopGuard("CRITICAL exposure and shutdown cancellation unsafe",true);return;
   }
   if(!returnToBatch){
      long d=GetLastActivePopup(mainWindow);
      if(!d || d==mainWindow) return;
      if((dialog!=0 && d!=dialog) || !Modal(d)){StopGuard("unexpected dialog with exposure",true);return;}
      dialog=d;
      if(!CancelOptions()){StopGuard("CRITICAL failed to cancel OFF with exposure",true);return;}
      returnToBatch=true;
      Print("BCG exposure before commit, cancelled OFF, checking cleanup budget");
      return;
   }
   if(!IsWindowEnabled(mainWindow) || GetLastActivePopup(mainWindow)!=mainWindow) return;
   if(OptionsCommand()!=optionsId || !Ready() || passes>=3){
      StopGuard("exposure before OFF, cleanup unavailable",true);return;
   }
   ResetDialog();stopping=false;
   Status("RESUMING BOUNDED CLEANUP");
}
void CheckShutdown(){
   if(returnToBatch || PositionsTotal()>0){ExposureBeforeCommit();return;}
   if(!FlatGate()){StopGuard("shutdown interrupted or exposure detected",true);return;}
   if(GetTickCount64()>=uiDeadline){StopGuard("OFF verification timed out",true);return;}
   if(committed){
      if(GetTickCount64()>=settleUntil && AlgoState()==0 && IsWindowEnabled(mainWindow) &&
         (!IsWindow(dialog) || !IsWindowVisible(dialog))) CompleteShutdown();
      return;
   }
   long d=GetLastActivePopup(mainWindow);
   if(!d || d==mainWindow || !Modal(d)) return;
   if(dialog && d!=dialog){StopGuard("Options dialog changed",true);return;}
   dialog=d;
   long ok=GetDlgItem(d,1);
   if(!DialogButton(d,ok,1,"OK") || !DialogButton(d,GetDlgItem(d,2),2,"Cancel")) return;
   if(AlgoState()==0){
      if(!CancelOptions()){StopGuard("already OFF but Cancel failed",true);return;}
      CompleteShutdown();return;
   }
   int found=LocateSwitch(d);
   if(found==0) return;
   if(found<0 || Deliver(checkBox,240,0,0)!=1 || !Modal(d) || !SwitchBox(checkBox) ||
      GetTickCount64()>=uiDeadline){
      StopGuard("OFF unavailable, checkbox or Options verification failed",true);return;
   }
   if(PositionsTotal()>0){ExposureBeforeCommit();return;}
   // Absolute unchecked assignment only. Deliver repeats the final gates.
   if(Deliver(checkBox,241,0,0)<0 || !Modal(d) || !DialogButton(d,ok,1,"OK") ||
      !SwitchBox(checkBox) || Deliver(checkBox,240,0,0)!=0 || GetTickCount64()>=uiDeadline){
      StopGuard("unchecked state or authorization unverified",true);return;
   }
   if(PositionsTotal()>0){ExposureBeforeCommit();return;}
   long result=Deliver(d,273,1,ok);
   // Independently sample both immediately, including after a message timeout.
   bool flat=VerifiedFlat();
   int flag=AlgoState();
   if(!flat){
      if(!committed && PositionsTotal()>0){ExposureBeforeCommit();return;}
      StopGuard("CRITICAL exposure or position read failure at OFF commit",true);return;
   }
   if(result<0 || flag<0){StopGuard("Options commit unverified",true);return;}
   uiDeadline=GetTickCount64()+2000;
   settleUntil=GetTickCount64()+100;
   Print("BCG OFF submitted, immediate positions=0 algo=",flag," awaiting readback, cycle=",cycle);
}
void Pump(){
   if(stopping){CheckShutdown();return;}
   if(!Bound()){StopGuard("terminal identity or DLL access lost",true);return;}
   if(!TerminalInfoInteger(TERMINAL_CONNECTED)){paused=true;return;}
   // Read-only reconciliation can finish even if an operator has already turned Algo OFF.
   if(waiting){
      Reconcile();
      if(!busy || waiting) return;
   }
   if(indexNow>=ArraySize(batch) && PositionsTotal()==0){
      if(ArraySize(rejected)>0){StopGuard("failed tickets require review even if now flat",true);return;}
      Shutdown();return;
   }
   // No second capture is permitted in snapshot-only mode. Finish all
   // original candidates, then leave any remaining exposure untouched.
   if(indexNow>=ArraySize(batch) && !IncludeNewPositions){
      StopGuard("SNAPSHOT_ONLY remaining exposure, no cleanup or OFF",true);return;
   }
   if(!Ready()){paused=true;return;}
   paused=false;
   if(indexNow>=ArraySize(batch)){
      if(passes>=3){StopGuard("cleanup limit",true);return;}
      passes++;
      if(!Snapshot()){StopGuard("unstable cleanup",true);return;}
      indexNow=0;
      int keep=0;
      for(int i=0;i<ArraySize(batch);i++){
         if(Quarantined(batch[i].ticket,batch[i].id)) continue;
         batch[keep].ticket=batch[i].ticket;
         batch[keep].id=batch[i].id;
         keep++;
      }
      if(ArrayResize(batch,keep)!=keep){StopGuard("cleanup allocation failed",true);return;}
      Print("BCG cleanup ",passes," count=",keep," rejected=",ArraySize(rejected));
      if(keep==0){
         if(ArraySize(rejected)>0) StopGuard("failed tickets require review",true);
         return;
      }
   }
   if(GetTickCount64()>=nextSend) Submit();
}
// Qualifying P/L and every captured ticket must come from one open IST
// window. Bracket every attempt, including the single immediate resample.
bool SameWindow(long startUTC,long endUTC){
   return endUTC>=startUTC && DayIST(startUTC)==DayIST(endUTC) && Window(startUTC)==Window(endUTC);
}
void Monitor(){
   preview=false;
   long started=UTCNow();
   bool known=Snapshot();
   long utc=UTCNow();
   if(!SameWindow(started,utc)){
      Print("BCG DISCARD_SNAPSHOT start_UTC=",Stamp(started)," end_UTC=",Stamp(utc),
            " start_IST=",Stamp(IST(started))," end_IST=",Stamp(IST(utc)));
      menuWait=0;
      if(utc<started || DayIST(started)!=sessionDay || DayIST(utc)!=sessionDay ||
         Window(started) || !Window(utc)){nextSample=0;return;}
      // Crossing 16:15 can only qualify on new prices and a new ticket list.
      if(!ValidSessionAt(utc)){StopGuard("session changed before resample");return;}
      started=UTCNow();
      known=Snapshot();
      utc=UTCNow();
      if(!SameWindow(started,utc) || !Window(started) || DayIST(utc)!=sessionDay){
         Print("BCG DISCARD_RESAMPLE start_UTC=",Stamp(started)," end_UTC=",Stamp(utc));
         nextSample=0;return;
      }
   }
   if(DayIST(utc)!=sessionDay){nextSample=0;return;}
   if(!ValidSessionAt(utc)){StopGuard("session changed during sample");return;}
   int count=known?ArraySize(batch):PositionsTotal();
   bool opened=Window(started) && Window(utc);
   if(!opened){
      paused=false;
      Audit(utc,false,count,known,"WAITING_FOR_IST_WINDOW");
      return;
   }
   if(!Permissions()){
      paused=true;
      Audit(utc,true,count,known,"PAUSED_CONNECTION_OR_PERMISSIONS");
      return;
   }
   paused=false;
   if(!known){Audit(utc,true,count,false,"UNSTABLE_SNAPSHOT");return;}
   if(!Eligible(count)){
      menuWait=0;
      Audit(utc,true,count,true,count==0?"NO_POSITIONS":(ExitRule==AT_OR_ABOVE_THRESHOLD?"BELOW_THRESHOLD":"INSIDE_WAIT_RANGE"));
      return;
   }
   if(!DryRun){
      if(!Bound()){StopGuard("terminal binding lost before trigger",true);return;}
      if(OptionsCommand()!=optionsId){
         if(!menuWait) menuWait=GetTickCount64()+6000;
         Audit(utc,true,count,true,"WAITING_FOR_OPTIONS_MENU");
         if(GetTickCount64()>=menuWait) StopGuard("OFF menu unavailable before trigger",true);
         return;
      }
      menuWait=0;
   }
   Audit(utc,true,count,true,DryRun?"WOULD_CLOSE_THEN_DISABLE_ALGO":"START_CLOSE_BATCH");
   if(DryRun){preview=true;return;}
   if(!Begin()){StopGuard("cannot start journal",true);return;}
   busy=true;indexNow=0;passes=0;attempts=0;waiting=false;
   Status("CLOSING");
   Pump();
}
void Step(){
   ulong now=GetTickCount64();
   if(confirmUntil!=0 && now>confirmUntil) StopGuard("confirmation expired");
   if(preflight){CheckPreflight();return;}
   if(!armed){ReviewResponse();WatchCompletion();return;}
   if(!Identity() || blocked || IsStopped()){StopGuard("account or session changed");return;}
   long utc=UTCNow(),day=DayIST(utc);
   if(day!=sessionDay || (busy && !Window(utc))){
      if(!ContinuousDailyMonitoring || day<sessionDay || busy){
         bool valid=Snapshot(false);
         Audit(utc,Window(utc),PositionsTotal(),valid,busy?"UNFINISHED_WINDOW_ENDED":"SESSION_EXPIRED_DISARMED");
         StopGuard("IST day or window ended");return;
      }
      sessionDay=day;nextSample=0;paused=false;menuWait=0;
      if(lastWindow==(Window(utc)?"OPEN":"CLOSED")) lastDecision="";
      Print("BCG continuous session next IST day ",TimeToString((datetime)IST(utc),TIME_DATE));
   }
   // CheckShutdown handles exposure on either side of the one-shot commit.
   if(busy){
      bool wasPaused=paused;
      Pump();
      if(armed && paused!=wasPaused) Status(paused?"PAUSED - check connection and permissions":"RESUMED");
   }else if(now>=nextSample){
      nextSample=(nextSample==0 || now-nextSample>=2000)?now+2000:nextSample+2000;
      Monitor();
   }
}
void OnTimer(){
   Step();
   ulong now=GetTickCount64();
   if(now>=nextDraw || displayedState!=State()){
      nextDraw=now+(busy?500:2000);
      displayedState=State();
      Draw();
   }
}
