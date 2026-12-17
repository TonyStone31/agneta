// The login watch on a Mac, through the Accessibility API. Part of loginwatch.
// A box is an element of that API, kept in a list of its own: Path names it
// there, Bus is the process it belongs to.

{$linkframework ApplicationServices}
{$linkframework Security}

function AXIsProcessTrustedWithOptions(Options: CFDictionaryRef): boolean; cdecl; external name 'AXIsProcessTrustedWithOptions';
function proc_pidpath(Pid: longint; Buffer: Pointer; Size: longword): longint; cdecl; external name 'proc_pidpath';
function SecCodeCopyGuestWithAttributes(Host: Pointer; Attributes: CFDictionaryRef; Flags: longword; out Guest: Pointer): OSStatus; cdecl;
  external name 'SecCodeCopyGuestWithAttributes';
function SecRequirementCreateWithString(Text: CFStringRef; Flags: longword; out Requirement: Pointer): OSStatus; cdecl; external name 'SecRequirementCreateWithString';
function SecCodeCheckValidity(Code: Pointer; Flags: longword; Requirement: Pointer): OSStatus; cdecl; external name 'SecCodeCheckValidity';

type
  TWebBrowser = record
    Ident, Team: string;   // as signed; no team for Apple's own
    AskFirst: boolean;     // shows its pages to Accessibility only when asked
  end;

const
  // The browsers whose pages get logins, told apart by their signature.
  // Any other program, also one showing a web page, gets them as a program.
  WebBrowsers: array[0..12] of TWebBrowser = (
    (Ident: 'com.apple.Safari'; Team: ''; AskFirst: False),
    (Ident: 'com.apple.SafariTechnologyPreview'; Team: ''; AskFirst: False),
    (Ident: 'com.google.Chrome'; Team: 'EQHXZ8M8AV'; AskFirst: True),
    (Ident: 'com.google.Chrome.beta'; Team: 'EQHXZ8M8AV'; AskFirst: True),
    (Ident: 'com.google.Chrome.canary'; Team: 'EQHXZ8M8AV'; AskFirst: True),
    (Ident: 'com.brave.Browser'; Team: 'KL8N8XSYF4'; AskFirst: True),
    (Ident: 'com.microsoft.edgemac'; Team: 'UBF8T346G9'; AskFirst: True),
    (Ident: 'org.mozilla.firefox'; Team: '43AQ936H96'; AskFirst: True),
    (Ident: 'org.mozilla.firefoxdeveloperedition'; Team: '43AQ936H96'; AskFirst: True),
    (Ident: 'org.mozilla.nightly'; Team: '43AQ936H96'; AskFirst: True),
    (Ident: 'com.vivaldi.Vivaldi'; Team: '4XF3XNRN6Y'; AskFirst: True),
    (Ident: 'com.operasoftware.Opera'; Team: 'A2P9LX4JPN'; AskFirst: True),
    (Ident: 'company.thebrowser.Browser'; Team: 'S6N382Y83G'; AskFirst: True));

const
  // elements kept at a time; the oldest go first
  MostKnown = 1024;
  MostText = 200;

var
  Known: array[0..MostKnown - 1] of AXUIElementRef;
  KnownSerial: array[0..MostKnown - 1] of int64;
  KnownCount: int64 = 0;
  KnownLock: TRTLCriticalSection;

function CFText(const S: string): CFStringRef;
begin
  Result := CFStringCreateWithCString(nil, PChar(S), kCFStringEncodingUTF8);
end;

function TextOf(Value: CFTypeRef): string;
var
  Buffer: array of char;
begin
  Result := '';
  if (Value = nil) or (CFGetTypeID(Value) <> CFStringGetTypeID) then
    Exit;
  // addresses to sign in with can be long
  SetLength(Buffer, CFStringGetMaximumSizeForEncoding(CFStringGetLength(CFStringRef(Value)), kCFStringEncodingUTF8) + 1);
  if CFStringGetCString(CFStringRef(Value), @Buffer[0], Length(Buffer), kCFStringEncodingUTF8) then
    Result := PChar(@Buffer[0]);
end;

// An attribute the caller releases, or nil.
function AttrOf(Element: AXUIElementRef; const Name: string): CFTypeRef;
var
  Key: CFStringRef;
begin
  Result := nil;
  if Element = nil then
    Exit;
  Key := CFText(Name);
  if AXUIElementCopyAttributeValue(Element, Key, Result) <> kAXErrorSuccess then
    Result := nil;
  CFRelease(Key);
end;

function TextAttr(Element: AXUIElementRef; const Name: string): string;
var
  Value: CFTypeRef;
begin
  Value := AttrOf(Element, Name);
  Result := TextOf(Value);
  if Value <> nil then
    CFRelease(Value);
end;

function SetFlag(Element: AXUIElementRef; const Name: string): boolean;
var
  Key: CFStringRef;
begin
  Key := CFText(Name);
  Result := AXUIElementSetAttributeValue(Element, Key, kCFBooleanTrue) = kAXErrorSuccess;
  CFRelease(Key);
end;

function FlagAttr(Element: AXUIElementRef; const Name: string): boolean;
var
  Value: CFTypeRef;
begin
  Value := AttrOf(Element, Name);
  Result := (Value <> nil) and (CFGetTypeID(Value) = CFBooleanGetTypeID) and CFBooleanGetValue(CFBooleanRef(Value));
  if Value <> nil then
    CFRelease(Value);
end;

function PidOf(Element: AXUIElementRef): longint;
var
  Pid: pid_t;
begin
  Pid := 0;
  if (Element = nil) or (AXUIElementGetPid(Element, Pid) <> kAXErrorSuccess) then
    Pid := 0;
  Result := Pid;
end;

// The name a box is known by from now on.
function BoxOf(Element: AXUIElementRef): TLoginBox;
var
  I, Slot: int64;
begin
  Result := Default(TLoginBox);
  if Element = nil then
    Exit;
  Result.Bus := IntToStr(PidOf(Element));
  EnterCriticalSection(KnownLock);
  try
    for I := Max(0, KnownCount - MostKnown) to KnownCount - 1 do
      if CFEqual(Known[I mod MostKnown], Element) then
      begin
        Result.Path := 'ax' + IntToStr(KnownSerial[I mod MostKnown]);
        Exit;
      end;
    Slot := KnownCount mod MostKnown;
    if Known[Slot] <> nil then
      CFRelease(Known[Slot]);
    Known[Slot] := AXUIElementRef(CFRetain(Element));
    KnownSerial[Slot] := KnownCount;
    Result.Path := 'ax' + IntToStr(KnownCount);
    Inc(KnownCount);
  finally
    LeaveCriticalSection(KnownLock);
  end;
end;

// The element of a box, for the caller to release, or nil when it is forgotten.
function ElementOf(const Box: TLoginBox): AXUIElementRef;
var
  Serial: int64;
begin
  Result := nil;
  if not Box.Path.StartsWith('ax') or not TryStrToInt64(Copy(Box.Path, 3, MaxInt), Serial) then
    Exit;
  EnterCriticalSection(KnownLock);
  if (Serial < KnownCount) and (Serial >= KnownCount - MostKnown) and (KnownSerial[Serial mod MostKnown] = Serial) then
    Result := AXUIElementRef(CFRetain(Known[Serial mod MostKnown]));
  LeaveCriticalSection(KnownLock);
end;

procedure ForgetKnown;
var
  I: integer;
begin
  for I := 0 to MostKnown - 1 do
    if Known[I] <> nil then
      CFRelease(Known[I]);
end;

function ParentOf(Element: AXUIElementRef): AXUIElementRef;
begin
  Result := AXUIElementRef(AttrOf(Element, 'AXParent'));
end;

function BoundsOf(Element: AXUIElementRef): TRect;
var
  Value: CFTypeRef;
  Where: CGPoint;
  Size: CGSize;
begin
  Result := Types.Rect(0, 0, 0, 0);
  Value := AttrOf(Element, 'AXPosition');
  if Value = nil then
    Exit;
  if not AXValueGetValue(AXValueRef(Value), kAXValueCGPointType, @Where) then
    Where := CGPointMake(0, 0);
  CFRelease(Value);
  Value := AttrOf(Element, 'AXSize');
  if Value = nil then
    Exit;
  if AXValueGetValue(AXValueRef(Value), kAXValueCGSizeType, @Size) then
    Result := Types.Bounds(Round(Where.x), Round(Where.y), Round(Size.Width), Round(Size.Height));
  CFRelease(Value);
end;

// How many characters are in a box, or -1 when it does not tell or is gone.
// The text of a password is never asked for.
function CharCount(Element: AXUIElementRef): integer;
var
  Value: CFTypeRef;
begin
  Result := -1;
  Value := AttrOf(Element, 'AXNumberOfCharacters');
  if Value = nil then
    Exit;
  if (CFGetTypeID(Value) <> CFNumberGetTypeID) or not CFNumberGetValue(CFNumberRef(Value), kCFNumberIntType, @Result) then
    Result := -1;
  CFRelease(Value);
end;

// Whether one can type into it; Secure for a password box.
function IsTextBox(const Role, Subrole: string; out Secure: boolean): boolean;
begin
  Secure := (Subrole = 'AXSecureTextField') or (Role = 'AXSecureTextField');
  Result := Secure or (Role = 'AXTextField') or (Role = 'AXComboBox');
end;

function IsSecure(Element: AXUIElementRef): boolean;
begin
  IsTextBox(TextAttr(Element, 'AXRole'), TextAttr(Element, 'AXSubrole'), Result);
end;

// What a box holds, never for a password.
function BoxText(Element: AXUIElementRef): string;
begin
  Result := '';
  if (Element <> nil) and not IsSecure(Element) then
    Result := Trim(Copy(TextAttr(Element, 'AXValue'), 1, MostText));
end;

// What a page calls a box, and what is written at it when that says nothing.
function WordsOf(Element: AXUIElementRef): string;
const
  Names: array[0..3] of string = ('AXDOMIdentifier', 'AXIdentifier', 'AXSubrole', 'AXRoleDescription');
  Labels: array[0..3] of string = ('AXTitle', 'AXDescription', 'AXPlaceholderValue', 'AXHelp');
var
  N: string;
begin
  Result := '';
  for N in Names do
    Result := Result + LowerCase(TextAttr(Element, N)) + ' ';
  if RankOf(' ' + Result) = 0 then
    for N in Labels do
      Result := Result + LowerCase(TextAttr(Element, N)) + ' ';
end;

function WordsOf(const Box: TLoginBox): string;
var
  Element: AXUIElementRef;
begin
  Element := ElementOf(Box);
  Result := WordsOf(Element);
  if Element <> nil then
    CFRelease(Element);
end;

// Our own windows, in this copy or another one.
function IsAgneta(ProcessID: longint): boolean;
var
  Mine, Theirs: array[0..1023] of char;
begin
  Result := ProcessID = longint(GetProcessID);
  if Result or (proc_pidpath(ProcessID, @Theirs[0], SizeOf(Theirs)) <= 0) or (proc_pidpath(GetProcessID, @Mine[0], SizeOf(Mine)) <= 0) then
    Exit;
  Result := StartsStr(ExtractFileName(string(PChar(@Mine[0]))), ExtractFileName(string(PChar(@Theirs[0]))));
end;

// Which of WebBrowsers the program is, by the signature it runs with, or -1.
function BrowserOf(ProcessID: longint): integer;
var
  Key, Rule: CFStringRef;
  Number: CFNumberRef;
  Attributes: CFDictionaryRef;
  Code, Requirement: Pointer;
  I: integer;
  Text: string;
begin
  Result := -1;
  Key := CFText('pid');
  Number := CFNumberCreate(nil, kCFNumberIntType, @ProcessID);
  Attributes := CFDictionaryCreate(nil, UnivPtrPtr(@Key), UnivPtrPtr(@Number), 1, @kCFTypeDictionaryKeyCallBacks, @kCFTypeDictionaryValueCallBacks);
  CFRelease(Number);
  CFRelease(Key);
  Code := nil;
  if (SecCodeCopyGuestWithAttributes(nil, Attributes, 0, Code) = noErr) and (Code <> nil) then
  begin
    for I := 0 to High(WebBrowsers) do
    begin
      if WebBrowsers[I].Team = '' then
        Text := Format('anchor apple and identifier "%s"', [WebBrowsers[I].Ident])
      else
        Text := Format('anchor apple generic and identifier "%s" and certificate leaf[subject.OU] = "%s"', [WebBrowsers[I].Ident, WebBrowsers[I].Team]);
      Rule := CFText(Text);
      Requirement := nil;
      if (SecRequirementCreateWithString(Rule, 0, Requirement) = noErr) and (Requirement <> nil) then
      begin
        if SecCodeCheckValidity(Code, 0, Requirement) = noErr then
          Result := I;
        CFRelease(Requirement);
      end;
      CFRelease(Rule);
      if Result >= 0 then
        Break;
    end;
    CFRelease(Code);
  end;
  CFRelease(Attributes);
end;

// The web page an element is on, the innermost one, for the caller to release.
function WebAreaOf(Element: AXUIElementRef): AXUIElementRef;
var
  I: integer;
  Up: AXUIElementRef;
begin
  Result := nil;
  if Element = nil then
    Exit;
  Element := AXUIElementRef(CFRetain(Element));
  for I := 1 to 100 do
  begin
    if TextAttr(Element, 'AXRole') = 'AXWebArea' then
      Exit(Element);
    Up := ParentOf(Element);
    CFRelease(Element);
    if Up = nil then
      Exit;
    Element := Up;
  end;
  CFRelease(Element);
end;

// The address of the page a box is on. In a frame it is the frame's own, as
// that is who gets the password.
function PageURL(Element: AXUIElementRef; out OnWebPage: boolean): string;
var
  I: integer;
  Up: AXUIElementRef;
  Value: CFTypeRef;
begin
  Result := '';
  OnWebPage := False;
  Element := AXUIElementRef(CFRetain(Element));
  for I := 1 to 100 do
  begin
    if TextAttr(Element, 'AXRole') = 'AXWebArea' then
    begin
      OnWebPage := True;
      Value := AttrOf(Element, 'AXURL');
      if (Value <> nil) and (CFGetTypeID(Value) = CFURLGetTypeID) then
        Result := TextOf(CFURLGetString(CFURLRef(Value)))
      else
        Result := TextOf(Value);
      if Value <> nil then
        CFRelease(Value);
      // a page that does not say where it is from gets nothing
      if (Result = '') or not StartsStr('about:', Result) then
        Break;
    end;
    Up := ParentOf(Element);
    CFRelease(Element);
    if Up = nil then
      Exit;
    Element := Up;
  end;
  CFRelease(Element);
end;

// Role, subrole and children at once, as each question goes to the other
// program. Children is nil or for the caller to release.
procedure Look3(Element: AXUIElementRef; out Role, Subrole: string; out Children: CFArrayRef);
var
  Names: array[0..2] of CFStringRef;
  Asked, Values: CFArrayRef;
  Value: CFTypeRef;
  I: integer;
begin
  Role := '';
  Subrole := '';
  Children := nil;
  Names[0] := CFText('AXRole');
  Names[1] := CFText('AXSubrole');
  Names[2] := CFText('AXChildren');
  Asked := CFArrayCreate(nil, UnivPtrPtr(@Names[0]), 3, @kCFTypeArrayCallBacks);
  for I := 0 to 2 do
    CFRelease(Names[I]);
  Values := nil;
  if (AXUIElementCopyMultipleAttributeValues(Element, Asked, 0, Values) = kAXErrorSuccess) and (Values <> nil) then
  begin
    if CFArrayGetCount(Values) = 3 then
    begin
      Role := TextOf(CFArrayGetValueAtIndex(Values, 0));
      Subrole := TextOf(CFArrayGetValueAtIndex(Values, 1));
      Value := CFArrayGetValueAtIndex(Values, 2);
      if (Value <> nil) and (CFGetTypeID(Value) = CFArrayGetTypeID) then
        Children := CFArrayRef(CFRetain(Value));
    end;
    CFRelease(Values);
  end;
  CFRelease(Asked);
end;

type
  TFoundBox = record
    Element: AXUIElementRef;   // the caller releases it
    Secure: boolean;
  end;
  TFoundBoxes = array of TFoundBox;

// The boxes one can type in, in the order of the page; frames inside are
// somebody else's. FirstSecure stops at the first box for a password. From a
// window, InPages looks into its web pages and only there.
function BoxesIn(Page: AXUIElementRef; MostNodes, MostMs: integer; FirstSecure, InPages: boolean): TFoundBoxes;
var
  Seen: integer;
  Start: QWord;
  Found: TFoundBoxes;

  procedure Walk(Element: AXUIElementRef; InWeb: boolean);
  var
    Role, Subrole: string;
    Children: CFArrayRef;
    Box: TFoundBox;
    I: integer;
  begin
    Inc(Seen);
    if (Seen > MostNodes) or (GetTickCount64 - Start > QWord(MostMs)) or (FirstSecure and (Found <> nil)) then
      Exit;
    Look3(Element, Role, Subrole, Children);
    if IsTextBox(Role, Subrole, Box.Secure) then
    begin
      if (InWeb or not InPages) and (Box.Secure or not FirstSecure) then
      begin
        Box.Element := AXUIElementRef(CFRetain(Element));
        Insert(Box, Found, Length(Found));
      end;
    end
    else if (Children <> nil) and ((Role <> 'AXWebArea') or CFEqual(Element, Page) or (InPages and not InWeb)) then
      for I := 0 to CFArrayGetCount(Children) - 1 do
        Walk(AXUIElementRef(CFArrayGetValueAtIndex(Children, I)), InWeb or (Role = 'AXWebArea'));
    if Children <> nil then
      CFRelease(Children);
  end;

begin
  Seen := 0;
  Found := nil;
  Start := GetTickCount64;
  if Page <> nil then
    Walk(Page, False);
  Result := Found;
end;

procedure ReleaseBoxes(const Boxes: TFoundBoxes);
var
  Box: TFoundBox;
begin
  for Box in Boxes do
    CFRelease(Box.Element);
end;

// InBrowser: the program is one of WebBrowsers. Pages elsewhere are no pages.
function Describe(Element: AXUIElementRef; InBrowser: boolean): TLoginField;
var
  Form: TLoginForm;
  Words: string;
  Secure: boolean;
begin
  Result := Default(TLoginField);
  Result.ProcessID := PidOf(Element);
  Result.Box.Bus := IntToStr(Result.ProcessID);
  if IsAgneta(Result.ProcessID) or not IsTextBox(TextAttr(Element, 'AXRole'), TextAttr(Element, 'AXSubrole'), Secure) then
    Exit;
  Result.Box := BoxOf(Element);
  Words := WordsOf(Element);
  if Secure then
    Result.Kind := lfPassword
  else
  begin
    if ForUserName(Words) then
      Result.Kind := lfUserName;
    Result.NameRank := RankOf(' ' + Words);
    if (Result.NameRank = 0) and ForCode(Words) then
      Result.Kind := lfCode;
  end;
  if (Result.Kind = lfNone) and (Result.NameRank = 0) then
    Exit;
  if InBrowser then
    Result.URL := PageURL(Element, Result.OnWebPage);
  if (Result.Kind = lfNone) and Result.OnWebPage then
  begin
    // a phone number signs one in when a password is asked for after it
    Result.Kind := lfUserName;
    Form := TLoginForm.Create(Result);
    if Form.Password.Path = '' then
      Result.Kind := lfNone;
    Form.Free;
  end;
  if Result.Kind = lfNone then
    Exit;
  Result.SigningUp := (Result.Kind = lfPassword) and ForSigningUp(Words, Copy(Result.URL, Length(SiteOf(Result.URL)) + 1));
  Result.CodeLike := (Result.Kind = lfPassword) and SaysCode(Words);
  if (Result.Kind in [lfUserName, lfCode]) and not Result.OnWebPage then
    Result.Kind := lfNone
  else
    Result.Bounds := BoundsOf(Element);
end;

{ TLoginForm }

constructor TLoginForm.Create(const Field: TLoginField);
var
  Here: AXUIElementRef;
  Page: AXUIElementRef;
  Boxes: TFoundBoxes;
  At, I: integer;

// A box just before the password that nothing is known about: one on the
// same line or right above it, and not for searching.
  function MayBeUser(Element: AXUIElementRef): boolean;
  var
    Words: string;
    R: TRect;
  begin
    Words := ' ' + WordsOf(Element);
    if Words.IndexOfAny(['search', 'find', 'query', ' q ', ' s ']) >= 0 then
      Exit(False);
    if ForUserName(Words) then
      Exit(True);
    R := BoundsOf(Element);
    Result := not R.IsEmpty and (R.Top <= Field.Bounds.Bottom) and (Field.Bounds.Top - R.Bottom < 3 * Field.Bounds.Height);
  end;

  function IsPassword(Index: integer): boolean;
  begin
    Result := (Index <= High(Boxes)) and Boxes[Index].Secure;
  end;

  function ForPresent(const Words: string): boolean;
  begin
    Result := (Pos('current', Words) > 0) or (Pos('old', Words) > 0);
  end;

begin
  inherited Create;
  if Field.Kind = lfPassword then
  begin
    Password := Field.Box;
    New := Field.Box;
  end
  else
    User := Field.Box;
  if not Field.OnWebPage then
    Exit;
  Here := ElementOf(Field.Box);
  Page := WebAreaOf(Here);
  Boxes := nil;
  At := -1;
  try
    if Page = nil then
      Exit;
    Boxes := BoxesIn(Page, 3000, 1500, False, False);
    for I := 0 to High(Boxes) do
      if CFEqual(Boxes[I].Element, Here) then
        At := I;
    if At < 0 then
      Exit;
    if Field.Kind = lfPassword then
    begin
      // with another password next to it this is for making or changing one
      if (At > 0) and not IsPassword(At - 1) and not IsPassword(At + 1) and MayBeUser(Boxes[At - 1].Element) then
        User := BoxOf(Boxes[At - 1].Element);
      // from the box for the present password on to the one for the new
      if IsPassword(At + 1) and (IsPassword(At + 2) or ForPresent(WordsOf(Boxes[At].Element))) then
        Inc(At);
      New := BoxOf(Boxes[At].Element);
      if IsPassword(At + 1) then
        Again := BoxOf(Boxes[At + 1].Element);
    end
    else
      for I := At + 1 to High(Boxes) do
        if IsPassword(I) then
        begin
          Password := BoxOf(Boxes[I].Element);
          Break;
        end;
  finally
    ReleaseBoxes(Boxes);
    if Page <> nil then
      CFRelease(Page);
    if Here <> nil then
      CFRelease(Here);
  end;
end;

// The program of the box comes in front, with the window it is in, as typing
// goes to the program in front.
function TLoginForm.Focus(const Box: TLoginBox): boolean;
var
  Element, App, Window, Front, System: AXUIElementRef;
  Action: CFStringRef;
  Start: QWord;
  Pid: longint;
begin
  Result := False;
  Element := ElementOf(Box);
  if Element = nil then
    Exit;
  Pid := PidOf(Element);
  App := AXUIElementCreateApplication(Pid);
  SetFlag(App, 'AXFrontmost');
  Window := AXUIElementRef(AttrOf(Element, 'AXWindow'));
  if Window <> nil then
  begin
    Action := CFText('AXRaise');
    AXUIElementPerformAction(Window, Action);
    CFRelease(Action);
    SetFlag(Window, 'AXMain');
    CFRelease(Window);
  end;
  SetFlag(Element, 'AXFocused');
  LastFocused := Box;
  System := AXUIElementCreateSystemWide;
  Start := GetTickCount64;
  repeat
    Front := AXUIElementRef(AttrOf(System, 'AXFocusedApplication'));
    Result := (PidOf(Front) = Pid) and FlagAttr(Element, 'AXFocused');
    if Front <> nil then
      CFRelease(Front);
    if not Result then
      Sleep(20);
  until Result or (GetTickCount64 - Start > 1000);
  CFRelease(System);
  CFRelease(App);
  CFRelease(Element);
end;

function HasFocus(const Box: TLoginBox): boolean;
var
  Element, App, Now: AXUIElementRef;
begin
  Result := False;
  Element := ElementOf(Box);
  if Element = nil then
    Exit;
  App := AXUIElementCreateApplication(PidOf(Element));
  Now := AXUIElementRef(AttrOf(App, 'AXFocusedUIElement'));
  Result := (Now <> nil) and CFEqual(Now, Element);
  if Now <> nil then
    CFRelease(Now);
  CFRelease(App);
  CFRelease(Element);
end;

// The same question, as the typing asks it before each character.
function TLoginForm.HasFocus(const Box: TLoginBox): boolean;
begin
  Result := LoginWatch.HasFocus(Box);
end;

function TLoginForm.WaitForText(const Box: TLoginBox; Length: integer): integer;
var
  Element: AXUIElementRef;
  Start: QWord;
begin
  Element := ElementOf(Box);
  Start := GetTickCount64;
  Result := CharCount(Element);
  while (Element <> nil) and (Result >= 0) and (Result <> Length) and (GetTickCount64 - Start <= 1500) do
  begin
    Sleep(10);
    Result := CharCount(Element);
  end;
  if Element <> nil then
    CFRelease(Element);
end;

{ TWebForm }

const
  RoleChoice = 'AXPopUpButton';

// What the page says about a box, without what is in it.
function ReadFormBox(Element: AXUIElementRef): TFormBox;
var
  Role: string;
  Secure: boolean;
  Title: CFTypeRef;
  Key: CFStringRef;
  Changes: boolean;
begin
  Result := Default(TFormBox);
  Role := TextAttr(Element, 'AXRole');
  if Role = RoleChoice then
    Result.Kind := bkChoice
  else if IsTextBox(Role, TextAttr(Element, 'AXSubrole'), Secure) or (Role = 'AXTextArea') then
  begin
    if Secure then
      Result.Kind := bkPassword
    else
      Result.Kind := bkText;
  end
  else
    Result.Kind := bkOther;
  Result.Name := TextAttr(Element, 'AXTitle');
  if Result.Name = '' then
    Result.Name := TextAttr(Element, 'AXDescription');
  if Result.Name = '' then
  begin
    // the label beside it
    Title := AttrOf(Element, 'AXTitleUIElement');
    if Title <> nil then
    begin
      Result.Name := TextAttr(AXUIElementRef(Title), 'AXTitle');
      if Result.Name = '' then
        Result.Name := TextAttr(AXUIElementRef(Title), 'AXValue');
      CFRelease(Title);
    end;
  end;
  Result.Hint := Trim(TextAttr(Element, 'AXPlaceholderValue') + ' ' + TextAttr(Element, 'AXHelp'));
  Result.HtmlID := TextAttr(Element, 'AXDOMIdentifier');
  Result.ReadOnly := not FlagAttr(Element, 'AXEnabled');
  if Result.Kind <> bkChoice then
  begin
    Changes := False;
    Key := CFText('AXValue');
    if (AXUIElementIsAttributeSettable(Element, Key, Changes) <> kAXErrorSuccess) or not Changes then
      Result.ReadOnly := True;
    CFRelease(Key);
  end;
end;

// The choices of a drop-down, for the caller to release with ReleaseBoxes.
// Some browsers only have them while the list is open.
function ChoicesIn(Element: AXUIElementRef): TFoundBoxes;
const
  MostChoices = 400;
  Deepest = 3;
var
  Found: TFoundBoxes;

  procedure Walk(From: AXUIElementRef; Depth: integer);
  var
    Role, Subrole: string;
    Children: CFArrayRef;
    Item: TFoundBox;
    I: integer;
  begin
    Look3(From, Role, Subrole, Children);
    if Role = 'AXMenuItem' then
    begin
      if Length(Found) < MostChoices then
      begin
        Item.Element := AXUIElementRef(CFRetain(From));
        Item.Secure := False;
        Insert(Item, Found, Length(Found));
      end;
    end
    else if (Children <> nil) and (Depth < Deepest) then
      for I := 0 to CFArrayGetCount(Children) - 1 do
        Walk(AXUIElementRef(CFArrayGetValueAtIndex(Children, I)), Depth + 1);
    if Children <> nil then
      CFRelease(Children);
  end;

begin
  Found := nil;
  Walk(Element, 0);
  Result := Found;
end;

// Adds the choices of a drop-down, and whether there is something in the box.
procedure ReadContents(Element: AXUIElementRef; var Box: TFormBox);
var
  Items: TFoundBoxes;
  I: integer;
  Now: string;
begin
  if Box.Kind <> bkChoice then
  begin
    Box.Filled := CharCount(Element) > 0;
    Exit;
  end;
  Now := TextAttr(Element, 'AXValue');
  Items := ChoicesIn(Element);
  SetLength(Box.Choices, Length(Items));
  for I := 0 to High(Items) do
    Box.Choices[I] := TextAttr(Items[I].Element, 'AXTitle');
  ReleaseBoxes(Items);
  // the first one is chosen until somebody chooses
  Box.Filled := (Box.Choices <> nil) and (Now <> '') and (Now <> Box.Choices[0]);
end;

// The address a page or frame gives for itself.
function AddressOf(Page: AXUIElementRef): string;
var
  Value: CFTypeRef;
begin
  Value := AttrOf(Page, 'AXURL');
  if (Value <> nil) and (CFGetTypeID(Value) = CFURLGetTypeID) then
    Result := TextOf(CFURLGetString(CFURLRef(Value)))
  else
    Result := TextOf(Value);
  if Value <> nil then
    CFRelease(Value);
end;

// The pages around an element, the innermost first, for the caller to release
// with ReleaseBoxes.
function PagesAround(Element: AXUIElementRef): TFoundBoxes;
var
  Page: TFoundBox;
  Up: AXUIElementRef;
begin
  Result := nil;
  Page.Secure := False;
  Page.Element := WebAreaOf(Element);
  while Page.Element <> nil do
  begin
    Insert(Page, Result, Length(Result));
    Up := ParentOf(Page.Element);
    Page.Element := WebAreaOf(Up);
    if Up <> nil then
      CFRelease(Up);
  end;
end;

procedure TWebForm.Read(const Box: TLoginBox);
const
  MostNodes = 3000;
  MostMs = 1500;
var
  Element: AXUIElementRef;
  Pages: TFoundBoxes;
  Top: AXUIElementRef;
  TopURL: string;
  Start: QWord;
  Seen, Forms, Frames: integer;

  procedure Walk(Node: AXUIElementRef; Form, Frame, Outer: integer; URL: string; Page: TRect; Hidden: boolean);
  var
    Role, Subrole, Own: string;
    Children: CFArrayRef;
    Around: TRect;
    B: TFormBox;
    Secure: boolean;
    I: integer;
  begin
    Inc(Seen);
    if (Seen > MostNodes) or (GetTickCount64 - Start > QWord(MostMs)) then
      Exit;
    Look3(Node, Role, Subrole, Children);
    if (Role = RoleChoice) or (Role = 'AXTextArea') or IsTextBox(Role, Subrole, Secure) then
    begin
      B := ReadFormBox(Node);
      ReadContents(Node, B);
      B.Form := Form;
      B.Frame := Frame;
      B.URL := URL;
      B.TopURL := TopURL;
      B.Hidden := Hidden or not CanBeSeen(BoundsOf(Node), Page);
      if CFEqual(Node, Element) then
        Here := Length(Boxes);
      Add(B, BoxOf(Node), Outer);
    end
    else
    begin
      if Subrole = 'AXLandmarkForm' then
      begin
        Inc(Forms);
        Form := Forms;
        if Frame = 0 then
          Outer := Form;
      end
      else if Role = 'AXWebArea' then
      begin
        Around := Page;
        Page := BoundsOf(Node);
        if not CFEqual(Node, Top) then
        begin
          Inc(Frames);
          Frame := Frames;
          Inc(Forms);
          Form := Forms;
          Hidden := Hidden or not CanBeSeen(Page, Around);
        end;
        Own := AddressOf(Node);
        // without an address of its own it belongs to the page around it
        if not StartsStr('about:', Own) then
          URL := Own;
      end;
      if Children <> nil then
        for I := 0 to CFArrayGetCount(Children) - 1 do
          Walk(AXUIElementRef(CFArrayGetValueAtIndex(Children, I)), Form, Frame, Outer, URL, Page, Hidden);
    end;
    if Children <> nil then
      CFRelease(Children);
  end;

begin
  Element := ElementOf(Box);
  if Element = nil then
    Exit;
  Pages := PagesAround(Element);
  if Pages <> nil then
  begin
    Top := Pages[High(Pages)].Element;
    TopURL := AddressOf(Top);
    Seen := 0;
    Forms := 0;
    Frames := 0;
    Start := GetTickCount64;
    Walk(Top, 0, 0, 0, TopURL, BoundsOf(Top), False);
  end;
  ReleaseBoxes(Pages);
  CFRelease(Element);
end;

// Whether the box is what a click there would hit.
function IsOnTop(Element: AXUIElementRef; const Point: TPoint): boolean;
var
  App, Hit, Up: AXUIElementRef;
  I: integer;
begin
  Result := False;
  Hit := nil;
  App := AXUIElementCreateApplication(PidOf(Element));
  if AXUIElementCopyElementAtPosition(App, Point.X, Point.Y, Hit) <> kAXErrorSuccess then
    Hit := nil;
  CFRelease(App);
  // it may be something in the box
  for I := 1 to 4 do
  begin
    if Hit = nil then
      Exit;
    Result := CFEqual(Hit, Element);
    if Result then
      Break;
    Up := ParentOf(Hit);
    CFRelease(Hit);
    Hit := Up;
  end;
  if Hit <> nil then
    CFRelease(Hit);
end;

function TWebForm.ReadAgain(Index: integer; Visible: boolean; out Box: TFormBox): boolean;
const
  PatienceMs = 700;
  HitsNeeded = 3;
var
  Element: AXUIElementRef;
  Pages: TFoundBoxes;
  Place: TRect;
  Start: QWord;
  I, Hits: integer;
  Seen: boolean;
begin
  Result := False;
  Box := Default(TFormBox);
  Element := ElementOf(Places[Index]);
  if Element = nil then
    Exit;
  Pages := PagesAround(Element);
  try
    Box := ReadFormBox(Element);
    if (Pages = nil) or (Box.Kind = bkOther) then
      Exit;
    ReadContents(Element, Box);
    Box.Form := Boxes[Index].Form;
    Box.Frame := Boxes[Index].Frame;
    Box.TopURL := AddressOf(Pages[High(Pages)].Element);
    for I := 0 to High(Pages) do
    begin
      Box.URL := AddressOf(Pages[I].Element);
      if not StartsStr('about:', Box.URL) then
        Break;
    end;
    Result := True;
    if not Visible then
      Exit;
    Start := GetTickCount64;
    Hits := 0;
    repeat
      Place := BoundsOf(Element);
      Seen := True;
      for I := 0 to High(Pages) do
        Seen := Seen and InSight(Place, BoundsOf(Pages[I].Element));
      if Seen and IsOnTop(Element, Place.CenterPoint) then
        Inc(Hits)
      else
        Hits := 0;
      if Hits = HitsNeeded then
        Exit;
      // the page may still be scrolling there
      Sleep(30);
    until GetTickCount64 - Start > PatienceMs;
    Box.Hidden := True;
  finally
    ReleaseBoxes(Pages);
    CFRelease(Element);
  end;
end;

function TWebForm.Choose(Index, Choice: integer): boolean;
const
  PatienceMs = 1000;
var
  Element: AXUIElementRef;
  Items: TFoundBoxes;
  Action: CFStringRef;
  Wanted: string;
  Start: QWord;
begin
  Result := False;
  Element := ElementOf(Places[Index]);
  if Element = nil then
    Exit;
  Items := ChoicesIn(Element);
  if (Choice >= 0) and (Choice <= High(Items)) then
  begin
    Wanted := Boxes[Index].Choices[Choice];
    if TextAttr(Items[Choice].Element, 'AXTitle') = Wanted then
    begin
      Action := CFText('AXPress');
      AXUIElementPerformAction(Items[Choice].Element, Action);
      CFRelease(Action);
      Start := GetTickCount64;
      repeat
        Result := TextAttr(Element, 'AXValue') = Wanted;
        if not Result then
          Sleep(20);
      until Result or (GetTickCount64 - Start > PatienceMs);
    end;
  end;
  ReleaseBoxes(Items);
  CFRelease(Element);
end;

type

  { TFormNotes }

  // Follows what becomes of a login form. Lives in the thread of the watch.
  TFormNotes = class
  private
    FWatch: TLoginWatch;
    FTyped: TTypedLogin;
    FRank: integer;        // of the user name in it
    FNameAt: QWord;        // when that was read last
    FName: TLoginField;    // the box for one that has the focus
    FBox: TLoginBox;       // the password box being followed
    FBoxAt: QWord;         // when it had the focus last
    FGoneAt: QWord;        // when it went away, or 0
    FNewAt: QWord;         // when a password was chosen on that site
    FPage: TLoginBox;      // the outermost page that box is on
    FWindow: TLoginBox;    // and the window of that page
    FLooked: QWord;
    FCodeBox: boolean;     // that box is for a code, the password was before it
    FEmptied: integer;     // how long the password was before the box was emptied
    FEmptiedAt: QWord;
    FCounted: QWord;       // when the password was counted last
    procedure Count(N: integer; Tick: QWord);
    procedure TakeName(const AName, URL: string; Rank: integer);
    procedure ReadName;
    function FormGone: boolean;
    function AsksPassword: boolean;
  public
    constructor Create(AWatch: TLoginWatch);
    procedure Enter(const Field: TLoginField);
    procedure Look;
  end;

const
  NameMs = 15 * 60000;
  LeftMs = 5 * 60000;
  SettleMs = 1500;

// The outermost page an element is on, frames and all.
function OuterPage(Element: AXUIElementRef): TLoginBox;
var
  Page, Up: AXUIElementRef;
begin
  Result := Default(TLoginBox);
  Page := WebAreaOf(Element);
  while Page <> nil do
  begin
    Result := BoxOf(Page);
    Up := ParentOf(Page);
    CFRelease(Page);
    Page := WebAreaOf(Up);
    if Up <> nil then
      CFRelease(Up);
  end;
end;

// The window an element is in, or nothing when it is in none.
function WindowOf(const Box: TLoginBox): TLoginBox;
var
  Element, Window: AXUIElementRef;
begin
  Result := Default(TLoginBox);
  Element := ElementOf(Box);
  Window := AXUIElementRef(AttrOf(Element, 'AXWindow'));
  if Window <> nil then
  begin
    Result := BoxOf(Window);
    CFRelease(Window);
  end;
  if Element <> nil then
    CFRelease(Element);
end;

constructor TFormNotes.Create(AWatch: TLoginWatch);
begin
  inherited Create;
  FWatch := AWatch;
end;

procedure TFormNotes.TakeName(const AName, URL: string; Rank: integer);
begin
  if AName = '' then
    Exit;
  if (Rank < 2) and (Pos('@', AName) > 1) then
    Rank := 2;
  if (FTyped.URL <> '') and (SiteScore(HostOf(URL), HostOf(FTyped.URL)) = 0) then
  begin
    FTyped := Default(TTypedLogin);
    FBox := Default(TLoginBox);
    FNewAt := 0;
    FGoneAt := 0;
  end;
  if (FTyped.UserName <> '') and (Rank < FRank) and (GetTickCount64 - FNameAt < NameMs) and (SiteScore(HostOf(URL), HostOf(FTyped.URL)) > 0) then
    Exit;
  FNameAt := GetTickCount64;
  FRank := Rank;
  if (AName = FTyped.UserName) and (URL = FTyped.URL) then
    Exit;
  FTyped.UserName := AName;
  FTyped.URL := URL;
  FWatch.SetTyped(FTyped, False);
end;

procedure TFormNotes.ReadName;
var
  Element: AXUIElementRef;
begin
  if FName.NameRank = 0 then
    Exit;
  Element := ElementOf(FName.Box);
  if Element = nil then
    Exit;
  TakeName(BoxText(Element), FName.URL, FName.NameRank);
  CFRelease(Element);
end;

procedure TFormNotes.Enter(const Field: TLoginField);
var
  Form: TLoginForm;
  Element: AXUIElementRef;
  SameForm: boolean;
begin
  ReadName;
  FName := Field;
  if (Field.Kind <> lfPassword) or not Field.OnWebPage or (HostOf(Field.URL) = '') then
    Exit;
  FBoxAt := GetTickCount64;
  FGoneAt := 0;
  if Field.Box.Path = FBox.Path then
    Exit;
  SameForm := (FBox.Path <> '') and not FormGone;
  if SiteScore(HostOf(Field.URL), HostOf(FTyped.URL)) = 0 then
  begin
    FTyped := Default(TTypedLogin);
    FNewAt := 0;
  end;
  FBox := Field.Box;
  Element := ElementOf(FBox);
  FPage := OuterPage(Element);
  FWindow := WindowOf(FPage);
  FTyped.URL := Field.URL;
  FTyped.Bounds := Field.Bounds;
  // a code that is asked for in a password box comes after the password
  FCodeBox := Field.CodeLike and (FTyped.Length >= LeastLength);
  if not FCodeBox then
    FTyped.Length := 0;
  FEmptied := 0;
  if not SameForm then
    FTyped.NewPassword := False;
  Form := TLoginForm.Create(Field);
  try
    if (Form.Again.Path <> '') or SameForm or Field.SigningUp then
      FTyped.NewPassword := True;
    if Form.User.Path <> '' then
    begin
      if Element <> nil then
        CFRelease(Element);
      Element := ElementOf(Form.User);
      TakeName(BoxText(Element), Field.URL, RankOf(' ' + WordsOf(Element)));
    end;
  finally
    Form.Free;
    if Element <> nil then
      CFRelease(Element);
  end;
end;

// Whether the page with the form was left, or took the form away. A box of a
// page that is gone no longer answers.
function TFormNotes.FormGone: boolean;
var
  Element: AXUIElementRef;
begin
  Element := ElementOf(FBox);
  // Chrome keeps answering for a page it left, only no longer in a window
  Result := (FWindow.Path = '') or (TextAttr(Element, 'AXRole') = '') or (WindowOf(FBox).Path <> FWindow.Path) or (WindowOf(FPage).Path <> FWindow.Path);
  if Element <> nil then
    CFRelease(Element);
end;

// Whether a page in the window in front of that program has a box for a
// password. The browser's own box to save one does not count.
function TFormNotes.AsksPassword: boolean;
var
  App, Window: AXUIElementRef;
  Boxes: TFoundBoxes;
begin
  Boxes := nil;
  App := AXUIElementCreateApplication(StrToIntDef(FBox.Bus, 0));
  Window := AXUIElementRef(AttrOf(App, 'AXFocusedWindow'));
  if Window <> nil then
  begin
    Boxes := BoxesIn(Window, 2000, 1500, True, True);
    CFRelease(Window);
  end;
  CFRelease(App);
  Result := Boxes <> nil;
  ReleaseBoxes(Boxes);
end;

procedure TFormNotes.Look;
var
  Tick: QWord;
  Place: TRect;
  Element: AXUIElementRef;
begin
  Tick := GetTickCount64;
  if FName.Kind <> lfNone then
  begin
    Element := ElementOf(FName.Box);
    Place := BoundsOf(Element);
    if Element <> nil then
      CFRelease(Element);
    if (Place <> FName.Bounds) and not Place.IsEmpty then
    begin
      FName.Bounds := Place;
      FWatch.SetPlace(Place);
    end;
  end;
  // the password is counted more often than the rest is looked at, as it is
  // sent soon after its last letter
  if (FBox.Path <> '') and (FGoneAt = 0) and (Tick - FCounted >= CountMs) then
  begin
    FCounted := Tick;
    Element := ElementOf(FBox);
    Count(CharCount(Element), Tick);
    if Element <> nil then
      CFRelease(Element);
  end;
  if Tick - FLooked < 400 then
    Exit;
  FLooked := Tick;
  ReadName;
  if FGoneAt > 0 then
  begin
    if Tick - FGoneAt < SettleMs then
      Exit;
    FGoneAt := 0;
    if FTyped.NewPassword then
      FNewAt := Tick;
    // Asked again: it was refused, or this is the page to sign in with the
    // new password. What comes of that tells.
    if not AsksPassword then
    begin
      FTyped.NewPassword := (FNewAt > 0) and (Tick - FNewAt < NameMs);
      FWatch.SetTyped(FTyped, True);
      FTyped := Default(TTypedLogin);
      FNewAt := 0;
    end;
    FBox := Default(TLoginBox);
    Exit;
  end;
  if FBox.Path = '' then
    Exit;
  if FName.Box.Path = FBox.Path then
    FBoxAt := Tick
  else if Tick - FBoxAt > LeftMs then
  begin
    FBox := Default(TLoginBox);
    Exit;
  end;
  if FormGone then
  begin
    FTyped.Length := LengthSent(FTyped.Length, FEmptied, Tick - FEmptiedAt);
    if FTyped.Length >= LeastLength then
      FGoneAt := Tick
    else
      FBox := Default(TLoginBox);
  end;
end;

// How long the password is now. A count is only as good as its moment, so
// Settled tells that the one before said the same.
procedure TFormNotes.Count(N: integer; Tick: QWord);
begin
  if (N < 0) or FCodeBox then
    Exit;
  // some pages empty the box before they send what was in it
  if (N = 0) and (FTyped.Length >= LeastLength) then
  begin
    FEmptied := FTyped.Length;
    FEmptiedAt := Tick;
  end;
  // once, when there is something in it
  if FTyped.NewPassword and (N >= LeastLength) and (FTyped.Length < LeastLength) then
  begin
    FTyped.Length := N;
    FWatch.SetTyped(FTyped, False);
  end;
  FTyped.Settled := N = FTyped.Length;
  FTyped.Length := N;
end;

// The system asks once whether Agneta may see and use the other programs'
// windows, and lists it under Privacy & Security, Accessibility.
procedure AskToWatch;
var
  Key: CFStringRef;
  Value: CFBooleanRef;
  Options: CFDictionaryRef;
begin
  Key := CFText('AXTrustedCheckOptionPrompt');
  Value := kCFBooleanTrue;
  Options := CFDictionaryCreate(nil, UnivPtrPtr(@Key), UnivPtrPtr(@Value), 1, @kCFTypeDictionaryKeyCallBacks, @kCFTypeDictionaryValueCallBacks);
  AXIsProcessTrustedWithOptions(Options);
  CFRelease(Options);
  CFRelease(Key);
end;

procedure FocusMoved(Observer: AXObserverRef; Element: AXUIElementRef; Notification: CFStringRef; RefCon: UnivPtr); mwpascal;
begin
  PBoolean(RefCon)^ := True;
end;

procedure WatchOnMac(Watch: TLoginWatch);
var
  System, App, Focused, Now: AXUIElementRef;
  Observer: AXObserverRef;
  Notes: TFormNotes;
  Field: TLoginField;
  Pid, FrontPid, Browser: longint;
  Moved, Changed, Check: boolean;
  AwayAt: QWord;
  Seen: QWord;
  Notice: CFStringRef;

  procedure StopObserving;
  begin
    if Observer <> nil then
    begin
      CFRunLoopRemoveSource(CFRunLoopGetCurrent, AXObserverGetRunLoopSource(Observer), kCFRunLoopDefaultMode);
      CFRelease(Observer);
      Observer := nil;
    end;
    if App <> nil then
      CFRelease(App);
    App := nil;
  end;

begin
  System := AXUIElementCreateSystemWide;
  // a program that does not answer holds nothing up for long
  AXUIElementSetMessagingTimeout(System, 0.8);
  Notice := CFText('AXFocusedUIElementChanged');
  Notes := TFormNotes.Create(Watch);
  App := nil;
  Observer := nil;
  Focused := nil;
  Pid := 0;
  Browser := -1;
  Seen := 0;
  Moved := False;
  AwayAt := 0;
  Field := Default(TLoginField);
  try
    while not Watch.Terminated do
    begin
      Changed := False;
      Check := False;
      // the program in front, but our own windows leave the box where it was
      if GetTickCount64 - Seen >= 250 then
      begin
        Seen := GetTickCount64;
        FrontPid := FrontProgram;
        // Back from a window of our own to the box asks for the list again,
        // but not after a mere click into the list.
        if (FrontPid <> 0) and IsAgneta(FrontPid) then
        begin
          if AwayAt = 0 then
            AwayAt := GetTickCount64;
        end
        else if (FrontPid = Pid) and (AwayAt > 0) then
        begin
          Changed := GetTickCount64 - AwayAt > 1500;
          AwayAt := 0;
        end
        else if (FrontPid <> 0) and (FrontPid <> Pid) then
        begin
          AwayAt := 0;
          StopObserving;
          Pid := FrontPid;
          App := AXUIElementCreateApplication(Pid);
          Browser := BrowserOf(Pid);
          // the first is for Chromium; newer ones and Firefox want the
          // second, and answer it with an error
          if (Browser >= 0) and WebBrowsers[Browser].AskFirst then
          begin
            SetFlag(App, 'AXManualAccessibility');
            SetFlag(App, 'AXEnhancedUserInterface');
          end;
          Moved := False;
          if AXObserverCreate(Pid, @FocusMoved, Observer) = kAXErrorSuccess then
          begin
            AXObserverAddNotification(Observer, App, Notice, @Moved);
            CFRunLoopAddSource(CFRunLoopGetCurrent, AXObserverGetRunLoopSource(Observer), kCFRunLoopDefaultMode);
          end
          else
            Observer := nil;
          Changed := True;
        end
        else
          // in case the program did not tell the focus moved
          Check := True;
      end;
      if Moved then
      begin
        Moved := False;
        Check := True;
      end;
      Now := nil;
      if (Changed or Check) and (App <> nil) then
        Now := AXUIElementRef(AttrOf(App, 'AXFocusedUIElement'));
      // Told again of the box it is in, as when the program comes back in
      // front: that is no new box.
      if not Changed and (Now <> nil) and (Focused <> nil) and CFEqual(Now, Focused) then
        CFRelease(Now)
      else if (App <> nil) and (Changed or (Check and ((Now <> nil) or (Focused <> nil)))) then
      begin
        if Focused <> nil then
          CFRelease(Focused);
        Focused := Now;
        Field := Default(TLoginField);
        if Focused <> nil then
          Field := Describe(Focused, Browser >= 0);
        Watch.SetCurrent(Field);
        Notes.Enter(Field);
        if Watch.WantsForms then
        begin
          Watch.SetForm(Default(TFormPlace));
          if (Focused <> nil) and (Browser >= 0) and MayBeFormBox(ReadFormBox(Focused)) then
            Watch.LookForForm(BoxOf(Focused), Pid, BoundsOf(Focused));
        end;
      end;
      Notes.Look;
      if Watch.WantsForms and (Watch.FPlace.Box.Path <> '') and (Focused <> nil) then
        Watch.MoveForm(BoundsOf(Focused));
      CFRunLoopRunInMode(kCFRunLoopDefaultMode, IfThen((Field.Kind = lfNone) and (Watch.FPlace.Box.Path = ''), 0.25, 0.15), True);
    end;
  finally
    StopObserving;
    if Focused <> nil then
      CFRelease(Focused);
    Notes.Free;
    CFRelease(Notice);
    CFRelease(System);
  end;
end;
