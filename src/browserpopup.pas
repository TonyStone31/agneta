unit browserpopup;

{$mode ObjFPC}{$H+}

// Browsers open a list of their own at a login box. This tells whether it is
// there, so it can be closed while Agneta shows a list. X11 and Windows; on
// a Mac only where the mouse is pressed is known.

interface

uses
  Types;

// Whether the program has a list open right below or above the box. Never
// while Shift, Ctrl or Alt is held, as closing it takes a key press.
function BrowserListOpen(const Field: TRect; ProcessID: longint): boolean;

// Whether the mouse is pressed there right now.
function PressedIn(const Area: TRect): boolean;

// Whether the window was closed, or hidden away. False where it is not known.
function WindowGone(Window: PtrUInt): boolean;

{$IFDEF DARWIN}
// The program in front, and back to it when a window of Agneta took its
// place, waiting until it is there. Only on a Mac does clicking a window do
// that.
function FrontProgram: longint;
procedure BringBack(ProcessID: longint);
{$ENDIF}

implementation

{$IF DEFINED(LINUX)}
uses
  ctypes, X, XLib, XAtom;

var
  Display: PDisplay = nil;
  Tried: boolean = False;

// A window can be gone before it is asked about, which by default would end
// the program.
function Ignore(ADisplay: PDisplay; Event: PXErrorEvent): cint; cdecl;
begin
  Result := 0;
end;

function OwnerOf(Window: TWindow): longint;
var
  Kind: TAtom;
  Format: cint;
  Count, Left: culong;
  Data: pcuchar;
begin
  Result := 0;
  Data := nil;
  if (XGetWindowProperty(Display, Window, XInternAtom(Display, '_NET_WM_PID', 0), 0, 1, 0, XA_CARDINAL, @Kind, @Format, @Count, @Left, @Data) = Success) and
    (Data <> nil) then
  begin
    if Count = 1 then
      Result := longint(pculong(Data)^);
    XFree(Data);
  end;
end;

function HasDisplay: boolean;
begin
  if not Tried then
  begin
    Tried := True;
    Display := XOpenDisplay(nil);
  end;
  Result := Display <> nil;
end;

function PressedIn(const Area: TRect): boolean;
var
  Dummy, Under: TWindow;
  Mask: cuint;
  X1, Y1, X2, Y2: cint;
begin
  Mask := 0;
  Result := HasDisplay and (XQueryPointer(Display, XDefaultRootWindow(Display), @Dummy, @Under, @X1, @Y1, @X2, @Y2, @Mask)) and
    (Mask and Button1Mask <> 0) and PtInRect(Area, Point(X1, Y1));
end;

function BrowserListOpen(const Field: TRect; ProcessID: longint): boolean;
const
  Near = 24;
var
  OldHandler: TXErrorHandler;
  Root, Dummy, Under: TWindow;
  Children: PWindow;
  Count, Mask: cuint;
  A: TXWindowAttributes;
  I, X1, X2, X3, X4: cint;
begin
  Result := False;
  if not HasDisplay then
    Exit;
  Root := XDefaultRootWindow(Display);
  OldHandler := XSetErrorHandler(@Ignore);
  Children := nil;
  Mask := 0;
  XQueryPointer(Display, Root, @Dummy, @Under, @X1, @X2, @X3, @X4, @Mask);
  if (Mask and (ShiftMask or ControlMask or Mod1Mask) = 0) and (XQueryTree(Display, Root, @Dummy, @Under, @Children, @Count) <> 0) and (Children <> nil) then
    for I := 0 to integer(Count) - 1 do
      if (XGetWindowAttributes(Display, Children[I], @A) <> 0) and (A.map_state = IsViewable) and (A.override_redirect <> 0) and
        (A.Width > 40) and (A.Height > 20) and (A.x < Field.Right) and (A.x + A.Width > Field.Left) and
        ((Abs(A.y - Field.Bottom) < Near) or (Abs(A.y + A.Height - Field.Top) < Near)) and (OwnerOf(Children[I]) = ProcessID) then
        Result := True;
  if Children <> nil then
    XFree(Children);
  XSync(Display, 0);
  XSetErrorHandler(OldHandler);
end;

function WindowGone(Window: PtrUInt): boolean;
var
  OldHandler: TXErrorHandler;
  A: TXWindowAttributes;
begin
  Result := False;
  if not HasDisplay or (Window = 0) then
    Exit;
  OldHandler := XSetErrorHandler(@Ignore);
  Result := (XGetWindowAttributes(Display, TWindow(Window), @A) = 0) or (A.map_state <> IsViewable);
  XSync(Display, 0);
  XSetErrorHandler(OldHandler);
end;

finalization
  if Display <> nil then
    XCloseDisplay(Display);
{$ELSEIF DEFINED(WINDOWS)}
uses
  Windows;

type
  TListSearch = record
    Field: TRect;
    ProcessID: DWORD;
    Found: boolean;
  end;
  PListSearch = ^TListSearch;

function PressedIn(const Area: TRect): boolean;
var
  P: TPoint;
begin
  // down now, or a short tap since the last call
  Result := (GetAsyncKeyState(VK_LBUTTON) <> 0) and GetCursorPos(P) and PtInRect(Area, P);
end;

// A window of its own that pops up right below or above the box.
function LookAt(W: HWND; Data: LPARAM): BOOL; stdcall;
const
  Near = 24;
var
  Search: PListSearch absolute Data;
  R: TRect;
  Owner: DWORD;
begin
  Result := True;
  Owner := 0;
  GetWindowThreadProcessId(W, @Owner);
  if (Owner <> Search^.ProcessID) or not IsWindowVisible(W) or (GetWindowLongW(W, GWL_STYLE) and longint(WS_POPUP) = 0) or
    (GetWindowLongW(W, GWL_STYLE) and WS_CAPTION = WS_CAPTION) or not GetWindowRect(W, R) then
    Exit;
  if (R.Width > 40) and (R.Height > 20) and (R.Left < Search^.Field.Right) and (R.Right > Search^.Field.Left) and
    ((Abs(R.Top - Search^.Field.Bottom) < Near) or (Abs(R.Bottom - Search^.Field.Top) < Near)) then
  begin
    Search^.Found := True;
    Result := False;
  end;
end;

function BrowserListOpen(const Field: TRect; ProcessID: longint): boolean;
var
  Search: TListSearch;
begin
  Result := False;
  if (GetKeyState(VK_SHIFT) < 0) or (GetKeyState(VK_CONTROL) < 0) or (GetKeyState(VK_MENU) < 0) then
    Exit;
  Search.Field := Field;
  Search.ProcessID := DWORD(ProcessID);
  Search.Found := False;
  EnumWindows(@LookAt, LPARAM(@Search));
  Result := Search.Found;
end;

function WindowGone(Window: PtrUInt): boolean;
begin
  Result := (Window <> 0) and (not IsWindow(HWND(Window)) or not IsWindowVisible(HWND(Window)));
end;

{$ELSE}
{$IFDEF DARWIN}
uses
  SysUtils, MacOSAll;

function PressedIn(const Area: TRect): boolean;
var
  Event: CGEventRef;
  Where: CGPoint;
begin
  Result := False;
  if CGEventSourceButtonState(kCGEventSourceStateCombinedSessionState, kCGMouseButtonLeft) = 0 then
    Exit;
  Event := CGEventCreate(nil);
  if Event = nil then
    Exit;
  Where := CGEventGetLocation(Event);
  CFRelease(Event);
  Result := Area.Contains(Types.Point(Round(Where.x), Round(Where.y)));
end;

// Chrome does not tell it is in front before it was asked for its pages, so
// then the owner of the topmost window has to do.
function FrontProgram: longint;
var
  System, App: AXUIElementRef;
  Pid: pid_t;
  List: CFArrayRef;
  Item: CFDictionaryRef;
  Value: CFTypeRef;
  Layer, Owner: SInt32;
  I: integer;
begin
  Result := 0;
  System := AXUIElementCreateSystemWide;
  App := nil;
  if (AXUIElementCopyAttributeValue(System, CFSTR('AXFocusedApplication'), CFTypeRef(App)) = kAXErrorSuccess) and (App <> nil) then
  begin
    if AXUIElementGetPid(App, Pid) = kAXErrorSuccess then
      Result := Pid;
    CFRelease(App);
  end;
  CFRelease(System);
  if Result <> 0 then
    Exit;
  List := CGWindowListCopyWindowInfo(kCGWindowListOptionOnScreenOnly or kCGWindowListExcludeDesktopElements, kCGNullWindowID);
  if List = nil then
    Exit;
  for I := 0 to CFArrayGetCount(List) - 1 do
  begin
    Item := CFDictionaryRef(CFArrayGetValueAtIndex(List, I));
    Layer := -1;
    Owner := 0;
    Value := CFDictionaryGetValue(Item, kCGWindowLayer);
    if Value <> nil then
      CFNumberGetValue(CFNumberRef(Value), kCFNumberSInt32Type, @Layer);
    Value := CFDictionaryGetValue(Item, kCGWindowOwnerPID);
    if Value <> nil then
      CFNumberGetValue(CFNumberRef(Value), kCFNumberSInt32Type, @Owner);
    // layer 0 is for the windows of programs
    if Layer = 0 then
    begin
      Result := Owner;
      Break;
    end;
  end;
  CFRelease(List);
end;

// The program itself is asked, as asking the system which one is in front
// waits for Agneta, which is busy here.
function IsFront(App: AXUIElementRef): boolean;
var
  Value: CFTypeRef;
begin
  Value := nil;
  Result := (AXUIElementCopyAttributeValue(App, CFSTR('AXFrontmost'), Value) = kAXErrorSuccess) and (Value <> nil) and
    (CFGetTypeID(Value) = CFBooleanGetTypeID) and CFBooleanGetValue(CFBooleanRef(Value));
  if Value <> nil then
    CFRelease(Value);
end;

procedure BringBack(ProcessID: longint);
var
  App: AXUIElementRef;
  Start: QWord;
begin
  if (ProcessID = 0) or (ProcessID = longint(GetProcessID)) then
    Exit;
  App := AXUIElementCreateApplication(ProcessID);
  if not IsFront(App) then
  begin
    AXUIElementSetAttributeValue(App, CFSTR('AXFrontmost'), kCFBooleanTrue);
    Start := GetTickCount64;
    while not IsFront(App) and (GetTickCount64 - Start < 1000) do
      Sleep(20);
  end;
  CFRelease(App);
end;
{$ELSE}

function PressedIn(const Area: TRect): boolean;
begin
  Result := False;
end;
{$ENDIF}

function BrowserListOpen(const Field: TRect; ProcessID: longint): boolean;
begin
  Result := False;
end;

// frmmainu asks the window manager on a Mac
function WindowGone(Window: PtrUInt): boolean;
begin
  Result := False;
end;

{$ENDIF}
end.
