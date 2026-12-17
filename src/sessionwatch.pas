unit SessionWatch;

{$mode ObjFPC}{$H+}

// Tells when nobody sits at the desktop anymore: the screen was locked, the
// computer goes to sleep, or another user took over. It sleeps until the
// system says so. Linux, Windows and macOS (screen lock and sleep) so far.

interface

uses
  Classes, SysUtils;

type

  { TSessionWatch }

  TSessionWatch = class
  private
    FOnLeft: TNotifyEvent;
    FWorker: TThread;
    {$IFDEF DARWIN}
    FRoot: UInt32;        // the Mac's power management, while listening
    FPowerPort: Pointer;
    FNotifier: UInt32;
    {$ENDIF}
    procedure Left;
  public
    constructor Create(AOnLeft: TNotifyEvent);
    destructor Destroy; override;
  end;

implementation

{$IFDEF LINUX}
uses
  BaseUnix, dbus, DBusAsk;
{$ENDIF}
{$IFDEF DARWIN}
uses
  MacOSAll;
{$ENDIF}

{$IFDEF LINUX}

type

  { TWorker }

  TWorker = class(TThread)
  private
    FOwner: TSessionWatch;
    FSession, FSystem: PDBusConnection;
    FWake: TFilDes;
    procedure Listen(Bus: PDBusConnection; const Rule: string);
    function OwnSession: string;
    function Says(Message: PDBusMessage): boolean;
    function Drain(var Bus: PDBusConnection): boolean;
  protected
    procedure Execute; override;
  public
    constructor Create(AOwner: TSessionWatch);
    destructor Destroy; override;
    procedure Stop;
  end;

const
  LoginService = 'org.freedesktop.login1';

constructor TWorker.Create(AOwner: TSessionWatch);
begin
  FOwner := AOwner;
  fpPipe(FWake);
  inherited Create(False);
end;

destructor TWorker.Destroy;
begin
  inherited Destroy;
  fpClose(FWake[0]);
  fpClose(FWake[1]);
end;

procedure TWorker.Stop;
var
  B: byte;
begin
  Terminate;
  B := 0;
  fpWrite(FWake[1], B, 1);
end;

procedure TWorker.Listen(Bus: PDBusConnection; const Rule: string);
begin
  dbus_bus_add_match(Bus, PChar('type=''signal'',' + Rule), nil);
  dbus_connection_flush(Bus);
end;

// The object of the session this program runs in, or ''.
function TWorker.OwnSession: string;
const
  Path = '/org/freedesktop/login1';
  Manager = 'org.freedesktop.login1.Manager';
var
  Reply: PDBusMessage;
  Iter: DBusMessageIter;
begin
  Result := GetEnvironmentVariable('XDG_SESSION_ID');
  if Result <> '' then
    Exit(AskText(FSystem, LoginService, Path, Manager, 'GetSession', [Result], 3000));
  Reply := AskBus(FSystem, LoginService, Path, Manager, 'GetSessionByPID', fpGetPid, 3000);
  if Reply = nil then
    Exit;
  if FirstValue(Reply, Iter) then
    Result := IterText(@Iter);
  dbus_message_unref(Reply);
end;

// Whether a signal means that the person left.
function TWorker.Says(Message: PDBusMessage): boolean;
var
  Name: string;
  Top, List, Pair, Value: DBusMessageIter;
  Flag: boolean;
begin
  Result := False;
  if dbus_message_get_type(Message) <> DBUS_MESSAGE_TYPE_SIGNAL then
    Exit;
  Name := dbus_message_get_member(Message);
  if Name = 'Lock' then
    Exit(True);
  if not FirstValue(Message, Top) then
    Exit;
  if (Name = 'ActiveChanged') or (Name = 'PrepareForSleep') then
    Exit(IterFlag(@Top, Flag) and Flag);
  if (Name <> 'PropertiesChanged') or (dbus_message_iter_next(@Top) = 0) or not Enter(@Top, List) then
    Exit;
  repeat
    if not Enter(@List, Pair) then
      Continue;
    Name := IterText(@Pair);
    if (dbus_message_iter_next(@Pair) <> 0) and Enter(@Pair, Value) and IterFlag(@Value, Flag) and
      (((Name = 'Active') and not Flag) or ((Name = 'LockedHint') and Flag)) then
      Exit(True);
  until dbus_message_iter_next(@List) = 0;
end;

// Reads all there is.
function TWorker.Drain(var Bus: PDBusConnection): boolean;
var
  Message: PDBusMessage;
begin
  Result := False;
  if Bus = nil then
    Exit;
  if dbus_connection_read_write(Bus, 0) = 0 then
  begin
    CloseBus(Bus);
    Exit;
  end;
  repeat
    Message := dbus_connection_pop_message(Bus);
    if Message = nil then
      Break;
    Result := Says(Message) or Result;
    dbus_message_unref(Message);
  until False;
end;

procedure TWorker.Execute;
var
  Files: array[0..2] of tpollfd;
  Count: integer;
  Path: string;
  Gone: boolean;

  procedure Add(Bus: PDBusConnection);
  var
    F: longint;
  begin
    if (Bus = nil) or (dbus_connection_get_unix_fd(Bus, @F) = 0) then
      Exit;
    Files[Count].fd := F;
    Inc(Count);
  end;

begin
  FSession := OpenBus(DBUS_BUS_SESSION);
  FSystem := OpenBus(DBUS_BUS_SYSTEM);
  if FSession <> nil then
    // each desktop has an interface of its own, all with the same signal
    Listen(FSession, 'member=''ActiveChanged''');
  if FSystem <> nil then
  begin
    Listen(FSystem, 'sender=''' + LoginService + ''',member=''PrepareForSleep''');
    Path := OwnSession;
    if Path <> '' then
      Listen(FSystem, 'sender=''' + LoginService + ''',path=''' + Path + '''');
  end;
  while not Terminated do
  begin
    Gone := Drain(FSession);
    Gone := Drain(FSystem) or Gone;
    if Gone and not Terminated then
      Queue(@FOwner.Left);
    FillChar(Files, SizeOf(Files), 0);
    Files[0].fd := FWake[0];
    Count := 1;
    Add(FSession);
    Add(FSystem);
    if Count = 1 then
      Break;
    for Count := 0 to High(Files) do
      Files[Count].events := POLLIN;
    Count := 1 + Ord(FSession <> nil) + Ord(FSystem <> nil);
    fpPoll(@Files[0], Count, -1);
  end;
  CloseBus(FSession);
  CloseBus(FSystem);
end;
{$ENDIF}

{$IFDEF WINDOWS}
uses
  Windows;

type

  { TWorker }

  // A hidden window of its own gets the session and power messages.
  TWorker = class(TThread)
  private
    FOwner: TSessionWatch;
    FWindow: HWND;
    FReady: PRTLEvent;
  protected
    procedure Execute; override;
  public
    constructor Create(AOwner: TSessionWatch);
    destructor Destroy; override;
    procedure Stop;
  end;

const
  WM_WTSSESSION_CHANGE = $02B1;
  WTS_CONSOLE_DISCONNECT = 2;
  WTS_REMOTE_DISCONNECT = 4;
  WTS_SESSION_LOCK = 7;
  NOTIFY_FOR_THIS_SESSION = 0;
  PBT_APMSUSPEND = 4;
  WatchClass = 'AgnetaSessionWatch';

function WTSRegisterSessionNotification(Wnd: HWND; Flags: DWORD): BOOL; stdcall; external 'wtsapi32.dll';
function WTSUnRegisterSessionNotification(Wnd: HWND): BOOL; stdcall; external 'wtsapi32.dll';

function WatchProc(Wnd: HWND; Msg: UINT; WP: WPARAM; LP: LPARAM): LRESULT; stdcall;
var
  Worker: TWorker;
begin
  Worker := TWorker(GetWindowLongPtrW(Wnd, GWLP_USERDATA));
  if (Worker <> nil) and not Worker.Terminated and (((Msg = WM_WTSSESSION_CHANGE) and
    (WP in [WTS_CONSOLE_DISCONNECT, WTS_REMOTE_DISCONNECT, WTS_SESSION_LOCK])) or
    ((Msg = WM_POWERBROADCAST) and (WP = PBT_APMSUSPEND))) then
    TThread.Queue(Worker, @Worker.FOwner.Left);
  if Msg = WM_DESTROY then
  begin
    WTSUnRegisterSessionNotification(Wnd);
    PostQuitMessage(0);
  end;
  Result := DefWindowProcW(Wnd, Msg, WP, LP);
end;

constructor TWorker.Create(AOwner: TSessionWatch);
begin
  FOwner := AOwner;
  FReady := RTLEventCreate;
  inherited Create(False);
end;

destructor TWorker.Destroy;
begin
  inherited Destroy;
  RTLEventDestroy(FReady);
end;

procedure TWorker.Stop;
begin
  RTLEventWaitFor(FReady);
  Terminate;
  if FWindow <> 0 then
    PostMessageW(FWindow, WM_CLOSE, 0, 0);
end;

procedure TWorker.Execute;
var
  WC: TWndClassW;
  Msg: TMsg;
begin
  FillChar(WC, SizeOf(WC), 0);
  WC.lpfnWndProc := @WatchProc;
  WC.hInstance := HInstance;
  WC.lpszClassName := WatchClass;
  RegisterClassW(WC);
  // a top-level window, as power messages skip message-only windows
  FWindow := CreateWindowExW(0, WatchClass, '', WS_POPUP, 0, 0, 0, 0, 0, 0, HInstance, nil);
  if FWindow <> 0 then
  begin
    SetWindowLongPtrW(FWindow, GWLP_USERDATA, LONG_PTR(Self));
    WTSRegisterSessionNotification(FWindow, NOTIFY_FOR_THIS_SESSION);
  end;
  RTLEventSetEvent(FReady);
  if FWindow = 0 then
    Exit;
  while integer(GetMessageW(@Msg, 0, 0, 0)) > 0 do
    DispatchMessageW(@Msg);
end;
{$ENDIF}

{$IFDEF DARWIN}
{$linkframework IOKit}

// Objective-C classes stop FPC 3.2.4 with line info on, so this takes the
// plain C calls of CoreFoundation and IOKit.
const
  MessageCanSystemSleep = $E0000270;
  MessageSystemWillSleep = $E0000280;

type
  TPowerCallback = procedure(RefCon: Pointer; Service, MessageType: UInt32; Argument: Pointer); cdecl;

function IORegisterForSystemPower(RefCon: Pointer; out Port: Pointer; Callback: TPowerCallback; out Notifier: UInt32): UInt32; cdecl; external name 'IORegisterForSystemPower';
function IODeregisterForSystemPower(var Notifier: UInt32): integer; cdecl; external name 'IODeregisterForSystemPower';
function IOAllowPowerChange(Root: UInt32; Id: PtrInt): integer; cdecl; external name 'IOAllowPowerChange';
function IONotificationPortGetRunLoopSource(Port: Pointer): CFRunLoopSourceRef; cdecl; external name 'IONotificationPortGetRunLoopSource';
procedure IONotificationPortDestroy(Port: Pointer); cdecl; external name 'IONotificationPortDestroy';
function IOServiceClose(Connect: UInt32): integer; cdecl; external name 'IOServiceClose';

procedure ScreenLocked(Center: CFNotificationCenterRef; Observer: UnivPtr; Name: CFStringRef; Obj: UnivPtr; Info: CFDictionaryRef); mwpascal;
begin
  TSessionWatch(Observer).Left;
end;

// Sleep waits until it is allowed, or for half a minute.
procedure PowerSays(RefCon: Pointer; Service, MessageType: UInt32; Argument: Pointer); cdecl;
begin
  if MessageType = MessageSystemWillSleep then
    TSessionWatch(RefCon).Left;
  if (MessageType = MessageSystemWillSleep) or (MessageType = MessageCanSystemSleep) then
    IOAllowPowerChange(TSessionWatch(RefCon).FRoot, PtrInt(Argument));
end;
{$ENDIF}

{ TSessionWatch }

constructor TSessionWatch.Create(AOnLeft: TNotifyEvent);
begin
  FOnLeft := AOnLeft;
  {$IF DEFINED(LINUX) or DEFINED(WINDOWS)}
  FWorker := TWorker.Create(Self);
  {$ENDIF}
  {$IFDEF DARWIN}
  // both call back on the main thread, through its run loop
  CFNotificationCenterAddObserver(CFNotificationCenterGetDistributedCenter, Self, @ScreenLocked, CFSTR('com.apple.screenIsLocked'), nil, CFNotificationSuspensionBehaviorDeliverImmediately);
  FRoot := IORegisterForSystemPower(Self, FPowerPort, @PowerSays, FNotifier);
  if FRoot <> 0 then
    CFRunLoopAddSource(CFRunLoopGetMain, IONotificationPortGetRunLoopSource(FPowerPort), kCFRunLoopCommonModes);
  {$ENDIF}
end;

destructor TSessionWatch.Destroy;
begin
  {$IF DEFINED(LINUX) or DEFINED(WINDOWS)}
  TWorker(FWorker).Stop;
  FWorker.WaitFor;
  TThread.RemoveQueuedEvents(FWorker);
  {$ENDIF}
  {$IFDEF DARWIN}
  CFNotificationCenterRemoveEveryObserver(CFNotificationCenterGetDistributedCenter, Self);
  if FRoot <> 0 then
  begin
    IODeregisterForSystemPower(FNotifier);
    IONotificationPortDestroy(FPowerPort);
    IOServiceClose(FRoot);
  end;
  {$ENDIF}
  FWorker.Free;
  inherited Destroy;
end;

procedure TSessionWatch.Left;
begin
  FOnLeft(Self);
end;

end.
