unit loginwatch;

{$mode ObjFPC}{$H+}

// Notices when a password box gets the focus, in any program that tells the
// desktop's accessibility service about its controls. It sleeps until such an
// event comes in. A password is never read, only how long it is; of the other
// boxes only the one for the user name is, so a login can be saved when the
// form was sent. Linux, Windows and macOS.

interface

uses
  Classes, SysUtils, Types, VaultStore, FormFields, SeenLogins;

type
  TLoginFieldKind = (lfNone, lfUserName, lfPassword, lfCode);

  // where the accessibility service finds a box
  TLoginBox = record
    Bus, Path: string;
  end;

  TLoginField = record
    Kind: TLoginFieldKind;
    Box: TLoginBox;
    Serial: int64;        // a new one for every focus change
    OnWebPage: boolean;
    URL: string;          // of the web page, when the browser tells it
    Bounds: TRect;        // of the box, on the screen
    ProcessID: longint;
    NameRank: integer;    // how likely a user name goes in here, 0 for not at all
    SigningUp: boolean;   // by its looks, for a new password
    CodeLike: boolean;    // a password box that by its names is for a code
  end;

  TLoginFieldEvent = procedure(const Field: TLoginField) of object;

  // What was typed into a login form on a web page, by whomever
  TTypedLogin = TSeenLogin;

  TTypedLoginEvent = procedure(const Login: TTypedLogin) of object;

  // A box of a form for a card or an address that has the focus
  TFormPlace = record
    Box: TLoginBox;               // Path is '' when there is none any more
    Kind: TEntryKind;             // ekCard or ekPerson
    URL, TopURL: string;          // of the frame it is in, and of the page in the tab
    OtherHosts: TStringDynArray;  // of other frames with boxes for the same entry
    Bounds: TRect;
    ProcessID: longint;
    Serial: int64;                // as in TLoginField
  end;
  TFormPlaceEvent = procedure(const Place: TFormPlace) of object;

  { TLoginWatch }

  TLoginWatch = class(TThread)
  private
    FLock: TRTLCriticalSection;
    FCurrent: TLoginField;
    FTyped, FSent: TTypedLogin;
    FOnChange: TLoginFieldEvent;
    FOnTyped, FOnSent: TTypedLoginEvent;
    FOnMoved: TLoginFieldEvent;
    FPlace: TFormPlace;
    FOnForm: TFormPlaceEvent;
    procedure SetForm(APlace: TFormPlace);
    procedure MoveForm(const Bounds: TRect);
    procedure LookForForm(const Box: TLoginBox; ProcessID: longint; const Bounds: TRect);
    function WantsForms: boolean;
    procedure ReportForm;
    procedure SetCurrent(AField: TLoginField);
    procedure SetPlace(const Bounds: TRect);
    procedure ReportMoved;
    procedure SetTyped(const Login: TTypedLogin; Sent: boolean);
    procedure Report;
    procedure ReportTyped;
    procedure ReportSent;
  protected
    procedure Execute; override;
  public
    // OnTyped tells the user name while it is typed, OnSent that the form went
    // away with a password in it and none was asked for after that.
    constructor Create(AOnChange: TLoginFieldEvent; AOnTyped, AOnSent: TTypedLoginEvent);
    destructor Destroy; override;
    // The box that has the focus now; Kind is lfNone for anything else.
    function Current: TLoginField;
    // For a box that got the focus back without its program telling.
    procedure TellAgain(const AField: TLoginField);
    // The box is elsewhere on the screen, as the page was scrolled.
    property OnMoved: TLoginFieldEvent read FOnMoved write FOnMoved;
    // What was typed into the last form.
    function Typed: TTypedLogin;
    // A box for a card or an address has the focus, was moved, or lost it. To
    // be set right after the watch was made; nothing is read for it without
    // OffersForms. A login box can be told here as well, after OnChange.
    property OnForm: TFormPlaceEvent read FOnForm write FOnForm;
    function Form: TFormPlace;
  end;

  { TLoginForm }

  // The user name and password boxes that belong together on a web page, and a
  // way to go from one to the other. For the main thread.
  TLoginForm = class
  private
    FBus: TObject;
  public
    User, Password: TLoginBox;
    // where a new password goes, and the box to repeat it in if there is one
    New, Again: TLoginBox;
    // Field is one of the two. The other stays empty when there is none.
    constructor Create(const Field: TLoginField);
    destructor Destroy; override;
    // Puts the focus there. False when it did not get it.
    function Focus(const Box: TLoginBox): boolean;
    // Whether it has the focus now.
    function HasFocus(const Box: TLoginBox): boolean;
    // Waits until what was typed has arrived, as going on sooner would put the
    // rest of it into the next box. Only the length is asked for; the result is
    // what it was in the end, or -1 when the box does not tell.
    function WaitForText(const Box: TLoginBox; Length: integer): integer;
  end;

  // Puts the focus into the box and replaces what is in it, in the window the
  // user picked the entry for and nowhere else. An empty text only puts the
  // focus there. Arrived is how many characters are in it then, or -1.
  TFillBoxEvent = function(Login: TLoginForm; const Box: TLoginBox; const Value: string; out Arrived: integer): boolean of object;

  { TWebForm }

  // All boxes of the form around a box on a web page, with those in its
  // frames. For one thread, and only for a short time, as pages change.
  TWebForm = class(TLoginForm)
  private
    FMeanings: TFormMeanings;
    FOuter: array of integer;   // of each box the form on the outermost page, also around its frame
    procedure Add(const Box: TFormBox; const Place: TLoginBox; Outer: integer);
    procedure Read(const Box: TLoginBox);
    // The box as it is now. Visible looks whether it can be seen at this
    // moment, with nothing in front of it. False when it is gone.
    function ReadAgain(Index: integer; Visible: boolean; out Box: TFormBox): boolean;
    function Choose(Index, Choice: integer): boolean;
    function FillOne(const Step: TFillStep; Entry: TVaultEntry; const Options: TFillOptions; FillBox: TFillBoxEvent): TFillStep;
  public
    Boxes: TFormBoxes;
    Places: array of TLoginBox;   // where each of them is
    Here: integer;                // the box it was made for, or -1
    constructor Create(const Box: TLoginBox);
    // What Fill would do now, for showing it first.
    function Plan(Entry: TVaultEntry; const Options: TFillOptions): TFillSteps;
    // Only after the user picked the entry. Each box is looked at again before
    // anything goes into it. The result tells what became of each.
    function Fill(Entry: TVaultEntry; const Options: TFillOptions; FillBox: TFillBoxEvent): TFillSteps;
    property Meanings: TFormMeanings read FMeanings;
  end;

var
  // the box TLoginForm.Focus put the focus in last
  LastFocused: TLoginBox;

// Whether the box has the focus in its program right now. Only a Mac tells;
// elsewhere it is True.
function HasFocus(const Box: TLoginBox): boolean;

implementation

{$IFDEF LINUX}
uses
  BaseUnix, Math, dbus, DBusAsk, StrUtils, SiteMatch;
{$ENDIF}
{$IFDEF DARWIN}
uses
  MacOSAll, Math, StrUtils, SiteMatch, BrowserPopup;
{$ENDIF}
{$IFDEF WINDOWS}
uses
  Windows, ActiveX, Math, StrUtils, SiteMatch;
{$ENDIF}

// What a box is for, from what the page calls it. The same on every system.

// User names are only told apart on web pages, by what the page calls them.
// A password box that shows its text is no password box to the browser.
function ForUserName(const Words: string): boolean;
begin
  Result := (Words.IndexOfAny(['pass', 'pwd', 'secret']) < 0) and (Words.IndexOfAny(['user', 'login', 'email', 'e-mail', 'identifier', 'account']) >= 0);
end;

// Of several boxes the one with the highest rank has the user name: a name
// goes before an address, and that before a phone number.
function RankOf(const Words: string): integer;
begin
  if Words.IndexOfAny(['search', 'find', 'query', 'pass', 'pwd', 'secret']) >= 0 then
    Result := 0
  else if Words.IndexOfAny(['user', 'login', 'identifier', 'account']) >= 0 then
    Result := 3
  else if ForUserName(Words) then
    Result := 2
  else if Words.IndexOfAny(['phone', 'mobile', ' tel ']) >= 0 then
    Result := 1
  else
    Result := 0;
end;

// A box for the digits of an authenticator.
function ForCode(const Words: string): boolean;
const
  Sure: array[0..9] of string = ('otp', '2fa', 'mfa', 'one-time', 'onetime', 'one time', 'verification', 'authenticat', 'passcode', 'security code');
  Other: array[0..12] of string = ('zip', 'post', 'promo', 'coupon', 'country', 'area', 'cvv', 'cvc', 'card', 'gift', 'discount', 'phone', 'mail');
begin
  Result := (Words.IndexOfAny(Other) < 0) and ((Words.IndexOfAny(Sure) >= 0) or (Pos('code', Words) > 0) or (Pos(' pin ', ' ' + Words) > 0));
end;

function ForSigningUp(const Words, URL: string): boolean;
const
  Signs: array[0..5] of string = ('signup', 'sign-up', 'sign_up', 'regist', 'join', 'create');
begin
  Result := ((LowerCase(URL).IndexOfAny(Signs) >= 0) and (LowerCase(URL).IndexOfAny(['login', 'signin', 'sign-in']) < 0)) or
    (Words.IndexOfAny(Signs) >= 0) or (Words.IndexOfAny(['new', 'confirm', 'again', 'repeat', 'choose']) >= 0);
end;

{$IF DEFINED(LINUX)}

const
  RoleEntry = 79;
  RolePasswordText = 40;
  RoleText = 61;
  RoleDocumentWeb = 95;
  RoleFrame = 23;
  RolePageTab = 37;
  RoleComboBox = 11;
  RoleForm = 87;
  RoleListItem = 32;
  RoleMenuItem = 35;
  // nothing to type in is below these
  RolesWithoutBoxes = [27 {image}, 43 {button}, 44 {radio button}, 7 {check box}, 88 {link}, 116 {text}];
  StateEditable = 7;
  StateEnabled = 8;
  StateFocused = 12;
  StateSelected = 23;
  StateVisible = 30;
  Accessible = 'org.a11y.atspi.Accessible';
  Properties = 'org.freedesktop.DBus.Properties';
  ReplyMs = 800;

type
  TNode = TLoginBox;
  TNodes = array of TNode;

  { TA11yBus }

  TA11yBus = class
  private
    FConnection: PDBusConnection;
    function Ask(const Node: TNode; const Iface, Method: string;
      const Args: array of string): PDBusMessage;
    function AskNumber(const Node: TNode; const Iface, Method: string;
      const Args: array of string): longword;
    // With numbers instead of texts. OnScreen adds that they are a place there.
    function AskNumbers(const Node: TNode; const Iface, Method: string; const Args: array of longint; OnScreen: boolean): PDBusMessage;
  public
    // Listening means being told about every focus change.
    constructor Create(Listening: boolean);
    destructor Destroy; override;
    function Role(const Node: TNode): longword;
    function Parent(const Node: TNode): TNode;
    // As the page has it.
    function TextProperty(const Node: TNode; const Which: string): string;
    // Its label, in small letters.
    function Name(const Node: TNode): string;
    // What the page says about a box, without what is in it.
    function ReadBox(const Node: TNode; R: longword): TFormBox;
    // The choices of a drop-down, in their order.
    function ChoicesOf(const Node: TNode): TNodes;
    // The address a page or frame gives for itself.
    function AddressOf(const Page: TNode): string;
    function AtPoint(const Page: TNode; const Point: TPoint): TNode;
    function Attribute(const Node: TNode; const Names: array of string): string;
    function PageURL(Node: TNode; out OnWebPage: boolean): string;
    function Bounds(const Node: TNode): TRect;
    function ProcessID(const Node: TNode): longint;
    function Children(const Node: TNode): TNodes;
    // Whether its parent still counts it among its children.
    function InParent(const Node: TNode): boolean;
    // One of the first 32 states.
    function HasState(const Node: TNode; State: integer): boolean;
    // How many characters are in a box, or -1 when it is gone.
    function TextLength(const Node: TNode): integer;
    function Text(const Node: TNode): string;
    property Connection: PDBusConnection read FConnection;
  end;

function AddressOfA11yBus: string;
var
  Session: PDBusConnection;
begin
  Result := '';
  Session := OpenBus(DBUS_BUS_SESSION);
  if Session = nil then
    Exit;
  Result := AskText(Session, 'org.a11y.Bus', '/org/a11y/bus', 'org.a11y.Bus', 'GetAddress', [], 5000);
  CloseBus(Session);
end;

// Who is at the place an address points to: a program and its object.
function ReadNode(Iter: PDBusMessageIter): TNode;
var
  Pair: DBusMessageIter;
begin
  Result := Default(TNode);
  if not Enter(Iter, Pair) then
    Exit;
  Result.Bus := IterText(@Pair);
  dbus_message_iter_next(@Pair);
  Result.Path := IterText(@Pair);
end;

{ TA11yBus }

constructor TA11yBus.Create(Listening: boolean);
var
  Address, Event: string;
  Registry: TNode;
  Reply: PDBusMessage;
begin
  inherited Create;
  Address := AddressOfA11yBus;
  if Address = '' then
    Exit;
  FConnection := OpenBus(Address);
  if (FConnection = nil) or (dbus_bus_register(FConnection, nil) = 0) or not Listening then
    Exit;
  dbus_bus_add_match(FConnection, 'type=''signal'',interface=''org.a11y.atspi.Event.Object'',' +
    'member=''StateChanged'',arg0=''focused''', nil);
  // programs stay silent about events nobody has asked the registry for
  Registry.Bus := 'org.a11y.atspi.Registry';
  Registry.Path := '/org/a11y/atspi/registry';
  Event := 'object:state-changed:focused';
  Reply := Ask(Registry, 'org.a11y.atspi.Registry', 'RegisterEvent', [Event]);
  if Reply <> nil then
    dbus_message_unref(Reply);
end;

destructor TA11yBus.Destroy;
begin
  CloseBus(FConnection);
  inherited Destroy;
end;

function TA11yBus.Ask(const Node: TNode; const Iface, Method: string;
  const Args: array of string): PDBusMessage;
begin
  Result := AskBus(FConnection, Node.Bus, Node.Path, Iface, Method, Args, ReplyMs);
end;

function TA11yBus.AskNumber(const Node: TNode; const Iface, Method: string;
  const Args: array of string): longword;
var
  Reply: PDBusMessage;
  Iter: DBusMessageIter;
begin
  Result := 0;
  Reply := Ask(Node, Iface, Method, Args);
  if Reply = nil then
    Exit;
  if FirstValue(Reply, Iter) then
    Result := longword(IterNumber(@Iter));
  dbus_message_unref(Reply);
end;

function TA11yBus.Role(const Node: TNode): longword;
begin
  Result := AskNumber(Node, Accessible, 'GetRole', []);
end;

function TA11yBus.ProcessID(const Node: TNode): longint;
var
  Daemon: TNode;
begin
  Daemon.Bus := 'org.freedesktop.DBus';
  Daemon.Path := '/org/freedesktop/DBus';
  Result := longint(AskNumber(Daemon, 'org.freedesktop.DBus', 'GetConnectionUnixProcessID', [Node.Bus]));
end;

function TA11yBus.Parent(const Node: TNode): TNode;
var
  Reply: PDBusMessage;
  Iter, Value: DBusMessageIter;
begin
  Result := Default(TNode);
  Reply := Ask(Node, Properties, 'Get', [Accessible, 'Parent']);
  if Reply = nil then
    Exit;
  if FirstValue(Reply, Iter) and Enter(@Iter, Value) then
    Result := ReadNode(@Value);
  dbus_message_unref(Reply);
end;

function TA11yBus.Children(const Node: TNode): TNodes;
var
  Reply: PDBusMessage;
  Iter, Items: DBusMessageIter;
begin
  Result := nil;
  Reply := Ask(Node, Accessible, 'GetChildren', []);
  if Reply = nil then
    Exit;
  if FirstValue(Reply, Iter) and Enter(@Iter, Items) then
    repeat
      Insert(ReadNode(@Items), Result, Length(Result));
    until dbus_message_iter_next(@Items) = 0;
  dbus_message_unref(Reply);
end;

function TA11yBus.InParent(const Node: TNode): boolean;
begin
  Result := longint(AskNumber(Node, Accessible, 'GetIndexInParent', [])) >= 0;
end;

function TA11yBus.HasState(const Node: TNode; State: integer): boolean;
var
  Reply: PDBusMessage;
  Iter, Items: DBusMessageIter;
begin
  Reply := Ask(Node, Accessible, 'GetState', []);
  if Reply = nil then
    Exit(False);
  Result := FirstValue(Reply, Iter) and Enter(@Iter, Items) and (IterNumber(@Items) and (1 shl State) <> 0);
  dbus_message_unref(Reply);
end;

function TA11yBus.TextProperty(const Node: TNode; const Which: string): string;
var
  Reply: PDBusMessage;
  Iter, Value: DBusMessageIter;
begin
  Result := '';
  Reply := Ask(Node, Properties, 'Get', [Accessible, Which]);
  if Reply = nil then
    Exit;
  if FirstValue(Reply, Iter) and Enter(@Iter, Value) then
    Result := IterText(@Value);
  dbus_message_unref(Reply);
end;

function TA11yBus.Name(const Node: TNode): string;
begin
  Result := LowerCase(TextProperty(Node, 'Name'));
end;

function TA11yBus.ReadBox(const Node: TNode; R: longword): TFormBox;
var
  Reply: PDBusMessage;
  Iter, Items, Pair: DBusMessageIter;
  Key, Value: string;
  States: longword;
begin
  Result := Default(TFormBox);
  case R of
    RoleEntry, RoleText: Result.Kind := bkText;
    RolePasswordText: Result.Kind := bkPassword;
    RoleComboBox: Result.Kind := bkChoice;
    else
      Result.Kind := bkOther;
  end;
  Result.Name := TextProperty(Node, 'Name');
  Result.Hint := TextProperty(Node, 'Description');
  Reply := Ask(Node, Accessible, 'GetAttributes', []);
  if Reply <> nil then
  begin
    if FirstValue(Reply, Iter) and Enter(@Iter, Items) then
      repeat
        if not Enter(@Items, Pair) then
          Continue;
        Key := IterText(@Pair);
        if dbus_message_iter_next(@Pair) = 0 then
          Continue;
        Value := IterText(@Pair);
        case Key of
          'id': Result.HtmlID := Value;
          'html-input-name', 'name': Result.HtmlName := Value;
          'text-input-type': Result.InputType := Value;
          'placeholder', 'placeholder-text': Result.Hint := Trim(Value + ' ' + Result.Hint);
          'maxlength': Result.MaxLength := Max(0, StrToIntDef(Value, 0));
        end;
      until dbus_message_iter_next(@Items) = 0;
    dbus_message_unref(Reply);
  end;
  Reply := Ask(Node, Accessible, 'GetState', []);
  States := 0;
  if Reply <> nil then
  begin
    if FirstValue(Reply, Iter) and Enter(@Iter, Items) then
      States := longword(IterNumber(@Items));
    dbus_message_unref(Reply);
  end;
  Result.Hidden := States and (1 shl StateVisible) = 0;
  Result.ReadOnly := (States and (1 shl StateEnabled) = 0) or ((Result.Kind <> bkChoice) and (States and (1 shl StateEditable) = 0));
end;

function TA11yBus.ChoicesOf(const Node: TNode): TNodes;
const
  Deepest = 3;   // the list, and groups in it
var
  Found: TNodes;

  procedure Collect(const From: TNode; Depth: integer);
  var
    Child: TNode;
  begin
    for Child in Children(From) do
      if Role(Child) in [RoleMenuItem, RoleListItem] then
        Insert(Child, Found, Length(Found))
      else if Depth < Deepest then
        Collect(Child, Depth + 1);
  end;

begin
  Found := nil;
  Collect(Node, 1);
  Result := Found;
end;

function TA11yBus.AskNumbers(const Node: TNode; const Iface, Method: string; const Args: array of longint; OnScreen: boolean): PDBusMessage;
var
  Call: PDBusMessage;
  Iter: DBusMessageIter;
  N: longint;
  Screen: longword;
begin
  Result := nil;
  Call := dbus_message_new_method_call(PChar(Node.Bus), PChar(Node.Path), PChar(Iface), PChar(Method));
  if Call = nil then
    Exit;
  dbus_message_iter_init_append(Call, @Iter);
  for N in Args do
    dbus_message_iter_append_basic(@Iter, DBUS_TYPE_INT32, @N);
  Screen := 0;
  if OnScreen then
    dbus_message_iter_append_basic(@Iter, DBUS_TYPE_UINT32, @Screen);
  Result := dbus_connection_send_with_reply_and_block(FConnection, Call, ReplyMs, nil);
  dbus_message_unref(Call);
end;

function TA11yBus.AtPoint(const Page: TNode; const Point: TPoint): TNode;
var
  Reply: PDBusMessage;
  Iter: DBusMessageIter;
begin
  Result := Default(TNode);
  Reply := AskNumbers(Page, 'org.a11y.atspi.Component', 'GetAccessibleAtPoint', [Point.X, Point.Y], True);
  if Reply = nil then
    Exit;
  if FirstValue(Reply, Iter) then
    Result := ReadNode(@Iter);
  dbus_message_unref(Reply);
end;

function TA11yBus.TextLength(const Node: TNode): integer;
var
  Reply: PDBusMessage;
  Iter, Value: DBusMessageIter;
begin
  Result := -1;
  Reply := Ask(Node, Properties, 'Get', ['org.a11y.atspi.Text', 'CharacterCount']);
  if Reply = nil then
    Exit;
  if FirstValue(Reply, Iter) and Enter(@Iter, Value) then
    Result := IterNumber(@Value, -1);
  dbus_message_unref(Reply);
end;

function TA11yBus.Text(const Node: TNode): string;
const
  Most = 200;
var
  Reply: PDBusMessage;
  Iter: DBusMessageIter;
begin
  Result := '';
  Reply := AskBus(FConnection, Node.Bus, Node.Path, 'org.a11y.atspi.Text', 'GetText', 0, Min(TextLength(Node), Most), ReplyMs);
  if Reply = nil then
    Exit;
  if FirstValue(Reply, Iter) then
    Result := Trim(IterText(@Iter));
  dbus_message_unref(Reply);
end;

// The values of the named attributes, one after the other.
function TA11yBus.Attribute(const Node: TNode; const Names: array of string): string;
var
  Reply: PDBusMessage;
  Iter, Items, Pair: DBusMessageIter;
begin
  Result := '';
  Reply := Ask(Node, Accessible, 'GetAttributes', []);
  if Reply = nil then
    Exit;
  if FirstValue(Reply, Iter) and Enter(@Iter, Items) then
    repeat
      if Enter(@Items, Pair) and AnsiMatchStr(IterText(@Pair), Names) and (dbus_message_iter_next(@Pair) <> 0) then
        Result := Result + LowerCase(IterText(@Pair)) + ' ';
    until dbus_message_iter_next(@Items) = 0;
  dbus_message_unref(Reply);
end;

function TA11yBus.AddressOf(const Page: TNode): string;
const
  // Chromium's name for it and Firefox's
  Names: array[0..1] of string = ('URI', 'DocURL');
var
  N, Answer: string;
begin
  Result := '';
  for N in Names do
  begin
    Answer := AskText(FConnection, Page.Bus, Page.Path, 'org.a11y.atspi.Document', 'GetAttributeValue', [N], ReplyMs);
    if Answer <> '' then
      Result := Answer;
    if (Result <> '') and not StartsStr('about:', Result) then
      Break;
  end;
  if Pos('steamloopback', Result) > 0 then
    Result := ProgramPage(Result, fpReadLink('/proc/' + IntToStr(ProcessID(Page)) + '/exe'));
end;

// The address of the page a control is on. In a frame it is the frame's own,
// as that is who gets the password, not the page around it. Frames without an
// address of their own belong to the page that made them.
function TA11yBus.PageURL(Node: TNode; out OnWebPage: boolean): string;
var
  I: integer;
  Answer: string;
begin
  Result := '';
  OnWebPage := False;
  for I := 1 to 100 do
  begin
    if (Node.Path = '') or EndsStr('/null', Node.Path) then
      Exit;
    if Role(Node) = RoleDocumentWeb then
    begin
      OnWebPage := True;
      Answer := AddressOf(Node);
      if Answer <> '' then
        Result := Answer;
      if (Result <> '') and not StartsStr('about:', Result) then
        Exit;
      // a page that does not say where it is from gets nothing
      if Result = '' then
        Exit;
    end;
    Node := Parent(Node);
  end;
end;

function TA11yBus.Bounds(const Node: TNode): TRect;
var
  Reply: PDBusMessage;
  Iter, Box: DBusMessageIter;
  V: array[0..3] of longint;
  I: integer;
begin
  Result := Rect(0, 0, 0, 0);
  // 0 is for places on the screen
  Reply := AskBus(FConnection, Node.Bus, Node.Path, 'org.a11y.atspi.Component', 'GetExtents', 0, ReplyMs);
  if Reply = nil then
    Exit;
  if FirstValue(Reply, Iter) and Enter(@Iter, Box) then
  begin
    for I := 0 to 3 do
    begin
      V[I] := IterNumber(@Box);
      dbus_message_iter_next(@Box);
    end;
    Result := ReportedPlace(V[0], V[1], V[2], V[3]);
  end;
  dbus_message_unref(Reply);
end;

// Our own master password box, in this copy or another one.
function IsAgneta(ProcessID: longint): boolean;
begin
  Result := (ProcessID = longint(GetProcessID)) or
    StartsStr(ExtractFileName(fpReadLink('/proc/self/exe')),
    ExtractFileName(fpReadLink('/proc/' + IntToStr(ProcessID) + '/exe')));
end;

// What a page calls a box.
function WordsOf(Bus: TA11yBus; const Node: TNode): string;
begin
  Result := Bus.Attribute(Node, ['id', 'text-input-type', 'html-input-name', 'name']);
end;

function Describe(Bus: TA11yBus; const Node: TNode): TLoginField;
var
  Form: TLoginForm;
  R: longword;
  Words: string;
begin
  Result := Default(TLoginField);
  Result.Box := Node;
  Result.ProcessID := Bus.ProcessID(Node);
  if IsAgneta(Result.ProcessID) then
    Exit;
  // Always asked: the question makes Chromium report the boxes inside frames
  // too, which it otherwise leaves out in its light mode.
  Words := WordsOf(Bus, Node);
  R := Bus.Role(Node);
  // what is written at the box, when its own names say nothing
  if ((R = RoleEntry) or (R = RoleText)) and (RankOf(' ' + Words) = 0) then
    Words := Words + Bus.Name(Node) + ' ';
  if R = RolePasswordText then
    Result.Kind := lfPassword
  else if ((R = RoleEntry) or (R = RoleText)) and ForUserName(Words) then
    Result.Kind := lfUserName;
  if (R = RoleEntry) or (R = RoleText) then
    Result.NameRank := RankOf(' ' + Words);
  if ((R = RoleEntry) or (R = RoleText)) and (Result.NameRank = 0) and ForCode(Words) then
    Result.Kind := lfCode;
  if (Result.Kind = lfNone) and (Result.NameRank = 0) then
    Exit;
  Result.URL := Bus.PageURL(Node, Result.OnWebPage);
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
    Result.Bounds := Bus.Bounds(Node);
end;

{ TLoginForm }

constructor TLoginForm.Create(const Field: TLoginField);
const
  MostNodes = 3000;
  MostMs = 1500;
var
  Bus: TA11yBus;
  Page: TNode;
  Boxes: TNodes;
  Roles: array of longword;
  Start: QWord;
  Seen, I, Here: integer;

  // all boxes one can type in, in the order of the page
  procedure Collect(const Node: TNode);
  var
    R: longword;
    Child: TNode;
  begin
    Inc(Seen);
    if (Seen > MostNodes) or (GetTickCount64 - Start > MostMs) then
      Exit;
    R := Bus.Role(Node);
    if (R = RoleEntry) or (R = RoleText) or (R = RolePasswordText) then
    begin
      if Node.Path = Field.Box.Path then
        Here := Length(Boxes);
      Insert(Node, Boxes, Length(Boxes));
      Insert(R, Roles, Length(Roles));
    end
    // a frame belongs to somebody else
    else if (R <> RoleDocumentWeb) or (Node.Path = Page.Path) then
      for Child in Bus.Children(Node) do
        Collect(Child);
  end;

  // A box just before the password that nothing is known about: one on the
  // same line or right above it, and not for searching.
  function MayBeUser(const Node: TNode): boolean;
  var
    Words: string;
    R: TRect;
  begin
    Words := ' ' + WordsOf(Bus, Node);
    if Words.IndexOfAny(['search', 'find', 'query', ' q ', ' s ']) >= 0 then
      Exit(False);
    if ForUserName(Words) then
      Exit(True);
    R := Bus.Bounds(Node);
    Result := not R.IsEmpty and (R.Top <= Field.Bounds.Bottom) and
      (Field.Bounds.Top - R.Bottom < 3 * Field.Bounds.Height);
  end;

  function IsPassword(Index: integer): boolean;
  begin
    Result := (Index <= High(Boxes)) and (Roles[Index] = RolePasswordText);
  end;

  function ForPresent(const Words: string): boolean;
  begin
    Result := (Pos('current', Words) > 0) or (Pos('old', Words) > 0);
  end;

begin
  inherited Create;
  Bus := TA11yBus.Create(False);
  FBus := Bus;
  if Field.Kind = lfPassword then
  begin
    Password := Field.Box;
    New := Field.Box;
  end
  else
    User := Field.Box;
  if (Bus.Connection = nil) or not Field.OnWebPage then
    Exit;
  Page := Field.Box;
  for I := 1 to 100 do
  begin
    Page := Bus.Parent(Page);
    if (Page.Path = '') or EndsStr('/null', Page.Path) then
      Exit;
    if Bus.Role(Page) = RoleDocumentWeb then
      Break;
  end;
  Boxes := nil;
  Roles := nil;
  Here := -1;
  Seen := 0;
  Start := GetTickCount64;
  Collect(Page);
  if Here < 0 then
    Exit;
  if Field.Kind = lfPassword then
  begin
    // with another password next to it this is for making or changing one
    if (Here > 0) and (Roles[Here - 1] <> RolePasswordText) and ((Here = High(Boxes)) or (Roles[Here + 1] <> RolePasswordText)) and MayBeUser(Boxes[Here - 1]) then
      User := Boxes[Here - 1];
    // from the box for the present password on to the one for the new
    if IsPassword(Here + 1) and (IsPassword(Here + 2) or ForPresent(WordsOf(Bus, Boxes[Here]))) then
      Inc(Here);
    New := Boxes[Here];
    if IsPassword(Here + 1) then
      Again := Boxes[Here + 1];
  end
  else
    for I := Here + 1 to High(Boxes) do
      if Roles[I] = RolePasswordText then
      begin
        Password := Boxes[I];
        Break;
      end;
end;

function TLoginForm.Focus(const Box: TLoginBox): boolean;
var
  Bus: TA11yBus;
  Reply: PDBusMessage;
  Start: QWord;
begin
  Result := False;
  Bus := TA11yBus(FBus);
  if (Box.Path = '') or (Bus.Connection = nil) then
    Exit;
  Reply := Bus.Ask(Box, 'org.a11y.atspi.Component', 'GrabFocus', []);
  if Reply <> nil then
    dbus_message_unref(Reply);
  Start := GetTickCount64;
  repeat
    if Bus.HasState(Box, StateFocused) then
      Exit(True);
    Sleep(20);
  until GetTickCount64 - Start > 1000;
end;

function TLoginForm.HasFocus(const Box: TLoginBox): boolean;
begin
  Result := (Box.Path <> '') and (TA11yBus(FBus).Connection <> nil) and TA11yBus(FBus).HasState(Box, StateFocused);
end;

function TLoginForm.WaitForText(const Box: TLoginBox; Length: integer): integer;
var
  Start: QWord;
begin
  Start := GetTickCount64;
  Result := TA11yBus(FBus).TextLength(Box);
  while (TA11yBus(FBus).Connection <> nil) and (Result <> Length) and (GetTickCount64 - Start <= 1500) do
  begin
    Sleep(10);
    Result := TA11yBus(FBus).TextLength(Box);
  end;
end;

{ TWebForm }

// The documents around a box, the innermost first, and the form on the
// outermost one that has it, if any.
function PagesAround(Bus: TA11yBus; Node: TNode; out Form: TNode): TNodes;
var
  I: integer;
  R: longword;
  Passed: TNode;
begin
  Result := nil;
  Form := Default(TNode);
  Passed := Default(TNode);
  for I := 1 to 100 do
  begin
    Node := Bus.Parent(Node);
    if (Node.Path = '') or EndsStr('/null', Node.Path) then
      Break;
    R := Bus.Role(Node);
    if R = RoleForm then
      Passed := Node
    else if R = RoleDocumentWeb then
    begin
      Insert(Node, Result, Length(Result));
      Form := Passed;
      Passed := Default(TNode);
    end;
  end;
end;

procedure TWebForm.Read(const Box: TLoginBox);
const
  MostNodes = 10000;
  MostMs = 1000;
  MostChoices = 400;
var
  Bus: TA11yBus;
  Pages: TNodes;
  Root: TNode;
  TopURL: string;
  Start: QWord;
  Seen, Forms, Frames: integer;

  procedure Take(const Node: TNode; R: longword; Form, Frame: integer; const URL: string; const Page: TRect; Hidden: boolean);
  var
    B: TFormBox;
    Items: TNodes;
    I: integer;
  begin
    B := Bus.ReadBox(Node, R);
    if B.Kind = bkChoice then
    begin
      Items := Bus.ChoicesOf(Node);
      if Length(Items) <= MostChoices then
        SetLength(B.Choices, Length(Items));
      for I := 0 to High(B.Choices) do
      begin
        B.Choices[I] := Bus.TextProperty(Items[I], 'Name');
        // the first one is chosen until somebody chooses
        if (I > 0) and Bus.HasState(Items[I], StateSelected) then
          B.Filled := True;
      end;
    end
    else
      B.Filled := Bus.TextLength(Node) > 0;
    B.Form := Form;
    B.Frame := Frame;
    B.URL := URL;
    B.TopURL := TopURL;
    B.Hidden := B.Hidden or Hidden or not CanBeSeen(Bus.Bounds(Node), Page);
    if Node.Path = Box.Path then
      Here := Length(Boxes);
    Add(B, Node, 0);   // only the one form is read here
  end;

  procedure Collect(const Node: TNode; Form, Frame: integer; URL: string; Page: TRect; Hidden: boolean);
  var
    R: longword;
    Child: TNode;
    Around: TRect;
    Own: string;
  begin
    Inc(Seen);
    if (Seen > MostNodes) or (GetTickCount64 - Start > MostMs) then
      Exit;
    R := Bus.Role(Node);
    case R of
      RoleEntry, RoleText, RolePasswordText, RoleComboBox:
      begin
        Take(Node, R, Form, Frame, URL, Page, Hidden);
        Exit;
      end;
      RoleForm:
      begin
        Inc(Forms);
        Form := Forms;
      end;
      RoleDocumentWeb:
      begin
        Around := Page;
        Page := Bus.Bounds(Node);
        if Node.Path <> Root.Path then
        begin
          Inc(Frames);
          Frame := Frames;
          Inc(Forms);
          Form := Forms;
          Hidden := Hidden or not CanBeSeen(Page, Around);
        end;
        Own := Bus.AddressOf(Node);
        // without an address of its own it belongs to the page around it
        if not StartsStr('about:', Own) then
          URL := Own;
      end;
    end;
    if R in RolesWithoutBoxes then
      Exit;
    for Child in Bus.Children(Node) do
      Collect(Child, Form, Frame, URL, Page, Hidden);
  end;

begin
  Bus := TA11yBus.Create(False);
  FBus := Bus;
  if (Bus.Connection = nil) or (Box.Path = '') then
    Exit;
  Pages := PagesAround(Bus, Box, Root);
  if Pages = nil then
    Exit;
  if Root.Path = '' then
    Root := Pages[High(Pages)];
  TopURL := Bus.AddressOf(Pages[High(Pages)]);
  Seen := 0;
  Forms := 0;
  Frames := 0;
  Start := GetTickCount64;
  Collect(Root, 0, 0, TopURL, Bus.Bounds(Pages[High(Pages)]), False);
end;

function TWebForm.ReadAgain(Index: integer; Visible: boolean; out Box: TFormBox): boolean;
const
  PatienceMs = 700;
  HitsNeeded = 3;
var
  Bus: TA11yBus;
  Pages, Items: TNodes;
  Form, Node: TNode;
  Place: TRect;
  Seen: boolean;
  Start: QWord;
  I, Hits: integer;
  Answer: string;
begin
  Box := Default(TFormBox);
  Bus := TA11yBus(FBus);
  Pages := PagesAround(Bus, Places[Index], Form);
  if Pages = nil then
    Exit(False);
  Box := Bus.ReadBox(Places[Index], Bus.Role(Places[Index]));
  Box.Form := Boxes[Index].Form;
  Box.Frame := Boxes[Index].Frame;
  Box.TopURL := Bus.AddressOf(Pages[High(Pages)]);
  for I := 0 to High(Pages) do
  begin
    Answer := Bus.AddressOf(Pages[I]);
    if not StartsStr('about:', Answer) then
    begin
      Box.URL := Answer;
      Break;
    end;
  end;
  if Box.Kind = bkChoice then
  begin
    Items := Bus.ChoicesOf(Places[Index]);
    SetLength(Box.Choices, Length(Items));
    for I := 0 to High(Items) do
    begin
      Box.Choices[I] := Bus.TextProperty(Items[I], 'Name');
      if (I > 0) and Bus.HasState(Items[I], StateSelected) then
        Box.Filled := True;
    end;
  end
  else
    Box.Filled := Bus.TextLength(Places[Index]) > 0;
  Result := True;
  if not Visible then
    Exit;
  Start := GetTickCount64;
  Hits := 0;
  repeat
    Place := Bus.Bounds(Places[Index]);
    Seen := not Box.Hidden;
    for I := 0 to High(Pages) do
      Seen := Seen and InSight(Place, Bus.Bounds(Pages[I]));
    if Seen then
    begin
      // What a click there would hit: the box, or something in it. Inside a
      // frame Chromium only tells that it is the frame, with nothing over it.
      Node := Bus.AtPoint(Pages[High(Pages)], Place.CenterPoint);
      if (Length(Pages) < 2) or (Node.Path <> Pages[0].Path) then
      begin
        for I := 1 to 3 do
          if (Node.Path <> '') and (Node.Path <> Places[Index].Path) then
            Node := Bus.Parent(Node);
        Seen := Node.Path = Places[Index].Path;
      end;
    end;
    // The page may still be scrolling there, and Chromium's first answer is a
    // guess that leaves out what lies over the box.
    if Seen then
      Inc(Hits)
    else
      Hits := 0;
    if Hits = HitsNeeded then
      Exit;
    Sleep(30);
  until GetTickCount64 - Start > PatienceMs;
  Box.Hidden := True;
end;

function TWebForm.Choose(Index, Choice: integer): boolean;
const
  PatienceMs = 1000;
var
  Bus: TA11yBus;
  Items: TNodes;
  Reply: PDBusMessage;
  Start: QWord;
begin
  Result := False;
  Bus := TA11yBus(FBus);
  Items := Bus.ChoicesOf(Places[Index]);
  if (Choice < 0) or (Choice > High(Items)) or (Bus.TextProperty(Items[Choice], 'Name') <> Boxes[Index].Choices[Choice]) then
    Exit;
  // Its first action is to choose it. Typing its text instead would tell the
  // page of every choice on the way.
  Reply := Bus.AskNumbers(Items[Choice], 'org.a11y.atspi.Action', 'DoAction', [0], False);
  if Reply <> nil then
    dbus_message_unref(Reply);
  Start := GetTickCount64;
  repeat
    if Bus.HasState(Items[Choice], StateSelected) then
      Exit(True);
    Sleep(20);
  until GetTickCount64 - Start > PatienceMs;
end;

type

  { TFormNotes }

  // Follows what becomes of a login form. Lives in the thread of the watch.
  TFormNotes = class
  private
    FBus: TA11yBus;
    FWatch: TLoginWatch;
    FTyped: TTypedLogin;
    FRank: integer;        // of the user name in it
    FNameAt: QWord;        // when that was read last
    FName: TLoginField;    // the box for one that has the focus
    FBox: TLoginBox;       // the password box being followed
    FBoxAt: QWord;         // when it had the focus last
    FGoneAt: QWord;        // when it went away, or 0
    FNewAt: QWord;         // when a password was chosen on that site
    FPage: TLoginBox;      // the page that box is on
    FTab: TLoginBox;       // of the browser, with that page
    FLast: TLoginBox;      // what had the focus anywhere last
    FLooked: QWord;
    FCodeBox: boolean;     // that box is for a code, the password was before it
    FEmptied: integer;     // how long the password was before the box was emptied
    FEmptiedAt: QWord;
    FCounted: QWord;       // when the password was counted last
    procedure Count(N: integer; Tick: QWord);
    procedure TakeName(const AName, URL: string; Rank: integer);
    procedure ReadName;
    function PageOf(Node: TLoginBox; out Window: TLoginBox): TLoginBox;
    function SelectedTab(const Window: TLoginBox): TLoginBox;
    function FormGone: boolean;
    function AsksPassword: boolean;
  public
    constructor Create(ABus: TA11yBus; AWatch: TLoginWatch);
    // The focus went to this box, or to something else (Kind is lfNone).
    procedure Enter(const Field: TLoginField);
    // To be called a few times a second.
    procedure Look;
  end;

const
  // how long a name typed on one page counts on the next ones
  NameMs = 15 * 60000;
  // and a filled form that was left is followed
  LeftMs = 5 * 60000;
  // the next page has come up by then
  SettleMs = 1500;

constructor TFormNotes.Create(ABus: TA11yBus; AWatch: TLoginWatch);
begin
  inherited Create;
  FBus := ABus;
  FWatch := AWatch;
end;

procedure TFormNotes.TakeName(const AName, URL: string; Rank: integer);
begin
  if AName = '' then
    Exit;
  if (Rank < 2) and (Pos('@', AName) > 1) then
    Rank := 2;
  // nothing of the last site belongs to this one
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
begin
  if FName.NameRank > 0 then
    TakeName(FBus.Text(FName.Box), FName.URL, FName.NameRank);
end;

procedure TFormNotes.Enter(const Field: TLoginField);
var
  Form: TLoginForm;
  Window: TLoginBox;
  SameForm: boolean;
begin
  ReadName;
  // another program having the focus says nothing about the page
  if (Field.Box.Path <> '') and ((FBox.Path = '') or (Field.Box.Bus = FBox.Bus)) then
    FLast := Field.Box;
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
  FPage := PageOf(FBox, Window);
  FTab := SelectedTab(Window);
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
    // 0 is for a box that only stands at the right place
    if Form.User.Path <> '' then
      TakeName(FBus.Text(Form.User), Field.URL, RankOf(' ' + WordsOf(FBus, Form.User)));
  finally
    Form.Free;
  end;
end;

// The outermost page something is on, frames and all, and the window around
// it. There is none when another tab is in front, or when the page was left and
// is only kept for the way back.
function TFormNotes.PageOf(Node: TLoginBox; out Window: TLoginBox): TLoginBox;
var
  I: integer;
begin
  Result := Default(TLoginBox);
  Window := Default(TLoginBox);
  for I := 1 to 100 do
  begin
    if (Node.Path = '') or EndsStr('/null', Node.Path) then
      Exit;
    case FBus.Role(Node) of
      RoleDocumentWeb:
      begin
        Result := Node;
        Window := Default(TLoginBox);
      end;
      RoleFrame:
        if Result.Path <> '' then
        begin
          Window := Node;
          Exit;
        end;
    end;
    Node := FBus.Parent(Node);
  end;
end;

// The tab in front in a browser window, or nothing when it has no tabs.
function TFormNotes.SelectedTab(const Window: TLoginBox): TLoginBox;
const
  MostNodes = 1500;
var
  Seen: integer;

  function Find(const Node: TNode; out Tab: TNode): boolean;
  var
    Child: TNode;
    R: longword;
  begin
    Tab := Node;
    Inc(Seen);
    if Seen > MostNodes then
      Exit(False);
    R := FBus.Role(Node);
    if R = RolePageTab then
      Exit(FBus.HasState(Node, StateSelected));
    if R <> RoleDocumentWeb then
      for Child in FBus.Children(Node) do
        if Find(Child, Tab) then
          Exit(True);
    Result := False;
  end;

begin
  Seen := 0;
  if (Window.Path = '') or not Find(Window, Result) then
    Result := Default(TLoginBox);
end;

// Whether the page with the form was left, or took the form away. It is still
// there when only another tab came in front.
function TFormNotes.FormGone: boolean;
var
  Window: TLoginBox;
begin
  // A box that was taken off its page still answers, but leads nowhere. Edge
  // keeps a page that was left under its window, though not among its children.
  if (PageOf(FBox, Window).Path <> FPage.Path) or not FBus.InParent(FPage) then
    Exit(True);
  Result := (Window.Path = '') and ((FTab.Path = '') or FBus.HasState(FTab, StateSelected));
end;

// Whether the page that is there now has a box for a password.
function TFormNotes.AsksPassword: boolean;
const
  MostNodes = 2000;
  MostMs = 1500;
var
  Page, Window: TNode;
  Start: QWord;
  Seen: integer;

  function Has(const Node: TNode): boolean;
  var
    Child: TNode;
  begin
    Inc(Seen);
    if (Seen > MostNodes) or (GetTickCount64 - Start > MostMs) then
      Exit(False);
    if FBus.Role(Node) = RolePasswordText then
      Exit(True);
    for Child in FBus.Children(Node) do
      if Has(Child) then
        Exit(True);
    Result := False;
  end;

begin
  Page := PageOf(FLast, Window);
  Seen := 0;
  Start := GetTickCount64;
  Result := (Window.Path <> '') and Has(Page);
end;

procedure TFormNotes.Look;
var
  Tick: QWord;
  Place: TRect;
begin
  Tick := GetTickCount64;
  if FName.Kind <> lfNone then
  begin
    Place := FBus.Bounds(FName.Box);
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
    Count(FBus.TextLength(FBox), Tick);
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

{$ELSEIF DEFINED(WINDOWS)}

{$I loginwatchwin.inc}

{$ELSE}
{$IFDEF DARWIN}
{$I loginwatchmac.inc}
{$ELSE}

constructor TLoginForm.Create(const Field: TLoginField);
begin
  inherited Create;
end;

function TLoginForm.Focus(const Box: TLoginBox): boolean;
begin
  Result := False;
end;

function TLoginForm.HasFocus(const Box: TLoginBox): boolean;
begin
  Result := False;
end;

function TLoginForm.WaitForText(const Box: TLoginBox; Length: integer): integer;
begin
  Result := -1;
end;

procedure TWebForm.Read(const Box: TLoginBox);
begin
end;

function TWebForm.ReadAgain(Index: integer; Visible: boolean; out Box: TFormBox): boolean;
begin
  Box := Default(TFormBox);
  Result := False;
end;

function TWebForm.Choose(Index, Choice: integer): boolean;
begin
  Result := False;
end;

{$ENDIF}
{$ENDIF}

{$IFNDEF DARWIN}
function HasFocus(const Box: TLoginBox): boolean;
begin
  Result := True;
end;

{$ENDIF}
destructor TLoginForm.Destroy;
begin
  // on Windows it is the thread's, and stays
  {$IFNDEF WINDOWS}
  FBus.Free;
  {$ENDIF}
  inherited Destroy;
end;

{ TWebForm }

constructor TWebForm.Create(const Box: TLoginBox);
var
  I, Outer: integer;
begin
  Here := -1;
  Read(Box);
  // the other forms of the page are not for this one
  if (Here >= 0) and (FOuter[Here] > 0) then
  begin
    Outer := FOuter[Here];
    for I := High(Boxes) downto 0 do
      if FOuter[I] <> Outer then
      begin
        Delete(Boxes, I, 1);
        Delete(Places, I, 1);
        Delete(FOuter, I, 1);
        if I < Here then
          Dec(Here);
      end;
  end;
  FMeanings := ReadForm(Boxes);
end;

procedure TWebForm.Add(const Box: TFormBox; const Place: TLoginBox; Outer: integer);
begin
  Insert(Box, Boxes, Length(Boxes));
  Insert(Place, Places, Length(Places));
  Insert(Outer, FOuter, Length(FOuter));
end;

function TWebForm.Plan(Entry: TVaultEntry; const Options: TFillOptions): TFillSteps;
begin
  Result := PlanFill(Boxes, FMeanings, Here, Entry, Options);
end;

function TWebForm.FillOne(const Step: TFillStep; Entry: TVaultEntry; const Options: TFillOptions; FillBox: TFillBoxEvent): TFillStep;
var
  Fresh: TFormBox;
  S: TFillStep;
  Arrived: integer;
  Known, Filled: boolean;
begin
  Result := Step;
  Result.Text := '';
  Result.Skip := srGone;
  // the focus brings it into view, when there is a way to
  if not ReadAgain(Step.Box, False, Fresh) or (Fresh.URL <> Boxes[Step.Box].URL) or (Fresh.TopURL <> Boxes[Step.Box].TopURL) then
    Exit;
  Filled := Fresh.Filled;
  if not FillBox(Self, Places[Step.Box], '', Arrived) or not ReadAgain(Step.Box, True, Fresh) then
    Exit;
  // what the page puts in by itself when it gets the focus, as a country code, is nobody's
  Fresh.Filled := Filled;
  if (Fresh.URL <> Boxes[Step.Box].URL) or (Fresh.TopURL <> Boxes[Step.Box].TopURL) then
    Exit;
  Boxes[Step.Box] := Fresh;
  FMeanings := ReadForm(Boxes);
  // the same rules again, for the box as it is now
  Known := False;
  for S in Plan(Entry, Options) do
    if (S.Box = Step.Box) and (S.Field = Step.Field) then
    begin
      Result := S;
      Known := True;
    end;
  if not Known or (Result.Skip <> srNone) then
    Exit;
  if Fresh.Kind = bkChoice then
  begin
    if not Choose(Step.Box, Result.Choice) then
      Result.Skip := srFailed;
  end
  else if not FillBox(Self, Places[Step.Box], Result.Text, Arrived) or ((Arrived >= 0) and (Arrived < CharsIn(Result.Text))) then
    Result.Skip := srFailed;
end;

function TWebForm.Fill(Entry: TVaultEntry; const Options: TFillOptions; FillBox: TFillBoxEvent): TFillSteps;
var
  I, Round: integer;
  First: boolean;
begin
  Result := Plan(Entry, Options);
  // The country goes first: with it the page brings the states to choose from.
  for Round := 1 to 2 do
    for I := 0 to High(Result) do
    begin
      First := Result[I].Field = ffCountry;
      if (First = (Round = 1)) and ((Result[I].Skip = srNone) or ((Result[I].Skip = srNoValue) and (Result[I].Field = ffRegion))) then
        Result[I] := FillOne(Result[I], Entry, Options, FillBox);
    end;
end;

{ TLoginWatch }

constructor TLoginWatch.Create(AOnChange: TLoginFieldEvent; AOnTyped, AOnSent: TTypedLoginEvent);
begin
  InitCriticalSection(FLock);
  FOnChange := AOnChange;
  FOnTyped := AOnTyped;
  FOnSent := AOnSent;
  {$IFDEF LINUX}
  dbus_threads_init_default;
  {$ENDIF}
  {$IFDEF DARWIN}
  AskToWatch;
  {$ENDIF}
  inherited Create(False);
end;

destructor TLoginWatch.Destroy;
begin
  Terminate;
  WaitFor;
  RemoveQueuedEvents(Self);
  inherited Destroy;
  DoneCriticalSection(FLock);
end;

function TLoginWatch.Current: TLoginField;
begin
  EnterCriticalSection(FLock);
  Result := FCurrent;
  LeaveCriticalSection(FLock);
end;

procedure TLoginWatch.SetCurrent(AField: TLoginField);
var
  Same: boolean;
begin
  EnterCriticalSection(FLock);
  Same := (AField.Kind = lfNone) and (FCurrent.Kind = lfNone);
  AField.Serial := FCurrent.Serial + 1;
  FCurrent := AField;
  LeaveCriticalSection(FLock);
  if not Same then
    Queue(Self, @Report);
end;

procedure TLoginWatch.TellAgain(const AField: TLoginField);
begin
  SetCurrent(AField);
end;

procedure TLoginWatch.Report;
begin
  if Assigned(FOnChange) then
    FOnChange(Current);
end;

procedure TLoginWatch.SetPlace(const Bounds: TRect);
begin
  EnterCriticalSection(FLock);
  FCurrent.Bounds := Bounds;
  LeaveCriticalSection(FLock);
  Queue(Self, @ReportMoved);
end;

procedure TLoginWatch.ReportMoved;
begin
  if Assigned(FOnMoved) then
    FOnMoved(Current);
end;

// Without it the watch does what it did before there were forms.
function TLoginWatch.WantsForms: boolean;
begin
  Result := OffersForms and Assigned(FOnForm);
end;

// The box has the focus and may be for a card or an address. The whole form
// is read only then, and after the news about a login box went out.
procedure TLoginWatch.LookForForm(const Box: TLoginBox; ProcessID: longint; const Bounds: TRect);
var
  WebForm: TWebForm;
  Place: TFormPlace;
begin
  Place := Default(TFormPlace);
  WebForm := TWebForm.Create(Box);
  try
    if FormKindAt(WebForm.Boxes, WebForm.Meanings, WebForm.Here, Place.Kind) then
    begin
      Place.Box := Box;
      Place.URL := WebForm.Boxes[WebForm.Here].URL;
      Place.TopURL := WebForm.Boxes[WebForm.Here].TopURL;
      Place.OtherHosts := OtherHosts(WebForm.Boxes, WebForm.Meanings, WebForm.Here, Place.Kind);
      Place.Bounds := Bounds;
      Place.ProcessID := ProcessID;
    end;
  finally
    WebForm.Free;
  end;
  if Place.Box.Path <> '' then
    SetForm(Place);
end;

function TLoginWatch.Form: TFormPlace;
begin
  EnterCriticalSection(FLock);
  Result := FPlace;
  Result.OtherHosts := Copy(FPlace.OtherHosts);
  LeaveCriticalSection(FLock);
end;

procedure TLoginWatch.SetForm(APlace: TFormPlace);
var
  Same: boolean;
begin
  EnterCriticalSection(FLock);
  Same := (APlace.Box.Path = '') and (FPlace.Box.Path = '');
  APlace.Serial := FCurrent.Serial;
  FPlace := APlace;
  LeaveCriticalSection(FLock);
  if not Same then
    Queue(Self, @ReportForm);
end;

procedure TLoginWatch.MoveForm(const Bounds: TRect);
var
  Place: TFormPlace;
begin
  Place := Form;
  if Bounds.IsEmpty or (Bounds = Place.Bounds) then
    Exit;
  Place.Bounds := Bounds;
  SetForm(Place);
end;

procedure TLoginWatch.ReportForm;
begin
  if Assigned(FOnForm) then
    FOnForm(Form);
end;

function TLoginWatch.Typed: TTypedLogin;
begin
  EnterCriticalSection(FLock);
  Result := FTyped;
  LeaveCriticalSection(FLock);
end;

procedure TLoginWatch.SetTyped(const Login: TTypedLogin; Sent: boolean);
begin
  EnterCriticalSection(FLock);
  if Sent then
    FSent := Login
  else
    FTyped := Login;
  LeaveCriticalSection(FLock);
  if Sent then
    Queue(Self, @ReportSent)
  else
    Queue(Self, @ReportTyped);
end;

procedure TLoginWatch.ReportTyped;
var
  Login: TTypedLogin;
begin
  EnterCriticalSection(FLock);
  Login := FTyped;
  LeaveCriticalSection(FLock);
  FOnTyped(Login);
end;

procedure TLoginWatch.ReportSent;
var
  Login: TTypedLogin;
begin
  EnterCriticalSection(FLock);
  Login := FSent;
  LeaveCriticalSection(FLock);
  FOnSent(Login);
end;

procedure TLoginWatch.Execute;
{$IF DEFINED(LINUX)}
var
  Bus: TA11yBus;
  Notes: TFormNotes;
  Msg: PDBusMessage;
  Field: TLoginField;
  Node, Focused: TNode;
  Iter: DBusMessageIter;
  Gained: dbus_int32_t;
  Changed: boolean;
begin
  Bus := TA11yBus.Create(True);
  Notes := TFormNotes.Create(Bus, Self);
  try
    if Bus.Connection = nil then
      Exit;
    Focused := Default(TNode);
    Field := Default(TLoginField);
    while not Terminated do
    begin
      // events that came in while a question was being answered are waiting already
      if (dbus_connection_get_dispatch_status(Bus.Connection) <> DBUS_DISPATCH_DATA_REMAINS) and
        (dbus_connection_read_write(Bus.Connection, IfThen((Field.Kind = lfNone) and (FPlace.Box.Path = ''), 500, 150)) = 0) then
        Break;
      // only the last of several focus changes is worth asking about
      Changed := False;
      Msg := dbus_connection_pop_message(Bus.Connection);
      while Msg <> nil do
      begin
        if (dbus_message_is_signal(Msg, 'org.a11y.atspi.Event.Object', 'StateChanged') <> 0) and
          (dbus_message_iter_init(Msg, @Iter) <> 0) and (dbus_message_iter_next(@Iter) <> 0) and
          (dbus_message_iter_get_arg_type(@Iter) = DBUS_TYPE_INT32) then
        begin
          dbus_message_iter_get_basic(@Iter, @Gained);
          Node.Bus := dbus_message_get_sender(Msg);
          Node.Path := dbus_message_get_path(Msg);
          if Gained = 1 then
          begin
            Focused := Node;
            Changed := True;
          end
          else if (Node.Bus = Focused.Bus) and (Node.Path = Focused.Path) then
          begin
            Focused := Default(TNode);
            Changed := True;
          end;
        end;
        dbus_message_unref(Msg);
        Msg := dbus_connection_pop_message(Bus.Connection);
      end;
      if Changed then
      begin
        Field := Default(TLoginField);
        if Focused.Path <> '' then
          Field := Describe(Bus, Focused);
        SetCurrent(Field);
        Notes.Enter(Field);
        if WantsForms then
        begin
          SetForm(Default(TFormPlace));
          if (Focused.Path <> '') and not IsAgneta(Bus.ProcessID(Focused)) and MayBeFormBox(Bus.ReadBox(Focused, Bus.Role(Focused))) then
            LookForForm(Focused, Bus.ProcessID(Focused), Bus.Bounds(Focused));
        end;
      end;
      Notes.Look;
      if WantsForms and (FPlace.Box.Path <> '') then
        MoveForm(Bus.Bounds(FPlace.Box));
    end;
  finally
    Notes.Free;
    Bus.Free;
  end;
end;
{$ELSEIF DEFINED(WINDOWS)}
begin
  WatchFocus(Self);
end;
{$ELSE}
begin
  {$IFDEF DARWIN}
  WatchOnMac(Self);
  {$ENDIF}
end;
{$ENDIF}

{$IFDEF DARWIN}
initialization
  InitCriticalSection(KnownLock);

finalization
  ForgetKnown;
  DoneCriticalSection(KnownLock);
{$ENDIF}
{$IFDEF WINDOWS}
finalization
  FreeAndNil(ThreadBus);
{$ENDIF}

end.
