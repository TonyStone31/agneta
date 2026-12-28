  // The login boxes on Windows, through UI Automation. Included by loginwatch.pas.
  // A box is known by its program and the runtime id UI Automation gives it; the
  // elements found are kept a while, so the main thread can reach them too.

const
  CLSID_CUIAutomation: TGUID = '{ff48dba4-60ef-4201-aa87-54103eef594e}';
  CLSID_CUIAutomation8: TGUID = '{e22ad333-b25f-460c-83d0-0581107395c9}';

  TreeScope_Descendants = 4;

  UIA_BoundingRectanglePropertyId = 30001;
  UIA_ProcessIdPropertyId = 30002;
  UIA_ControlTypePropertyId = 30003;
  UIA_NamePropertyId = 30005;
  UIA_HasKeyboardFocusPropertyId = 30008;
  UIA_IsEnabledPropertyId = 30010;
  UIA_AutomationIdPropertyId = 30011;
  UIA_ClassNamePropertyId = 30012;
  UIA_HelpTextPropertyId = 30013;
  UIA_IsPasswordPropertyId = 30019;
  UIA_IsOffscreenPropertyId = 30022;
  UIA_FrameworkIdPropertyId = 30024;
  UIA_ValueValuePropertyId = 30045;
  UIA_ValueIsReadOnlyPropertyId = 30046;
  UIA_SelectionItemIsSelectedPropertyId = 30079;
  UIA_AriaRolePropertyId = 30101;
  UIA_FullDescriptionPropertyId = 30159;
  UIA_SelectionItemPatternId = 10010;
  UIA_TextPatternId = 10014;

  UIA_ComboBoxControlTypeId = 50003;
  UIA_EditControlTypeId = 50004;
  UIA_ListItemControlTypeId = 50007;
  UIA_TabItemControlTypeId = 50019;
  UIA_DocumentControlTypeId = 50030;

  ReplyMs = 800;

type
  IUIAutomationElement = interface;

  IUIAutomationCondition = interface(IUnknown)
    ['{352ffba8-0973-437c-a61f-f64cafd81df9}']
  end;

  IUIAutomationElementArray = interface(IUnknown)
    ['{14314595-b4bc-4055-95f2-58f2e42c9855}']
    function get_Length(out Length: integer): HRESULT; stdcall;
    function GetElement(Index: integer; out Element: IUIAutomationElement): HRESULT; stdcall;
  end;

  // Only the first methods, as far as they are used.
  IUIAutomationElement = interface(IUnknown)
    ['{d22108aa-8ac5-49a5-837b-37bbb3d7591e}']
    function SetFocus: HRESULT; stdcall;
    function GetRuntimeId(out RuntimeId: PSafeArray): HRESULT; stdcall;
    function FindFirst(Scope: longint; Condition: IUIAutomationCondition; out Found: IUIAutomationElement): HRESULT; stdcall;
    function FindAll(Scope: longint; Condition: IUIAutomationCondition; out Found: IUIAutomationElementArray): HRESULT; stdcall;
    function FindFirstBuildCache(Scope: longint; Condition: IUIAutomationCondition; CacheRequest: Pointer; out Found: IUIAutomationElement): HRESULT; stdcall;
    function FindAllBuildCache(Scope: longint; Condition: IUIAutomationCondition; CacheRequest: Pointer; out Found: IUIAutomationElementArray): HRESULT; stdcall;
    function BuildUpdatedCache(CacheRequest: Pointer; out Updated: IUIAutomationElement): HRESULT; stdcall;
    function GetCurrentPropertyValue(PropertyId: longint; out Value: TVariantArg): HRESULT; stdcall;
    function GetCurrentPropertyValueEx(PropertyId: longint; IgnoreDefault: longbool; out Value: TVariantArg): HRESULT; stdcall;
    function GetCachedPropertyValue(PropertyId: longint; out Value: TVariantArg): HRESULT; stdcall;
    function GetCachedPropertyValueEx(PropertyId: longint; IgnoreDefault: longbool; out Value: TVariantArg): HRESULT; stdcall;
    function GetCurrentPatternAs(PatternId: longint; const IID: TGUID; out Pattern): HRESULT; stdcall;
    function GetCachedPatternAs(PatternId: longint; const IID: TGUID; out Pattern): HRESULT; stdcall;
    function GetCurrentPattern(PatternId: longint; out Pattern: IUnknown): HRESULT; stdcall;
  end;

  IUIAutomationTextRange = interface(IUnknown)
    ['{a543cc6a-f4ae-494b-8239-c814481187a8}']
    function Clone(out Range: IUnknown): HRESULT; stdcall;
    function Compare(Range: IUnknown; out Same: longbool): HRESULT; stdcall;
    function CompareEndpoints(Endpoint: longint; Range: IUnknown; Target: longint; out Comparison: integer): HRESULT; stdcall;
    function ExpandToEnclosingUnit(TextUnit: longint): HRESULT; stdcall;
    function FindAttribute(Attr: longint; const Value: TVariantArg; Backward: longbool; out Found: IUnknown): HRESULT; stdcall;
    function FindText(Text: pwidechar; Backward, IgnoreCase: longbool; out Found: IUnknown): HRESULT; stdcall;
    function GetAttributeValue(Attr: longint; out Value: TVariantArg): HRESULT; stdcall;
    function GetBoundingRectangles(out Boxes: PSafeArray): HRESULT; stdcall;
    function GetEnclosingElement(out Element: IUIAutomationElement): HRESULT; stdcall;
    function GetText(MaxLength: integer; out Text: pwidechar): HRESULT; stdcall;
  end;

  IUIAutomationTextPattern = interface(IUnknown)
    ['{32eba289-3583-42c9-9c59-3b6d9a1e9b6a}']
    function RangeFromPoint(Pt: TPoint; out Range: IUIAutomationTextRange): HRESULT; stdcall;
    function RangeFromChild(Child: IUIAutomationElement; out Range: IUIAutomationTextRange): HRESULT; stdcall;
    function GetSelection(out Ranges: IUnknown): HRESULT; stdcall;
    function GetVisibleRanges(out Ranges: IUnknown): HRESULT; stdcall;
    function get_DocumentRange(out Range: IUIAutomationTextRange): HRESULT; stdcall;
  end;

  // Only the first method.
  IUIAutomationSelectionItemPattern = interface(IUnknown)
    ['{a8efa66a-0fda-421a-9194-38021f3578ea}']
    function Select: HRESULT; stdcall;
  end;

  IUIAutomationTreeWalker = interface(IUnknown)
    ['{4042c624-389c-4afc-a630-9df854a541fc}']
    function GetParentElement(Element: IUIAutomationElement; out Parent: IUIAutomationElement): HRESULT; stdcall;
    function GetFirstChildElement(Element: IUIAutomationElement; out First: IUIAutomationElement): HRESULT; stdcall;
    function GetLastChildElement(Element: IUIAutomationElement; out Last: IUIAutomationElement): HRESULT; stdcall;
    function GetNextSiblingElement(Element: IUIAutomationElement; out Next: IUIAutomationElement): HRESULT; stdcall;
  end;

  IUIAutomationFocusChangedEventHandler = interface(IUnknown)
    ['{c270f6b5-5c69-4290-9745-7a7f97169468}']
    function HandleFocusChangedEvent(Sender: IUIAutomationElement): HRESULT; stdcall;
  end;

  // Every method up to the ones for focus events, in the order of the vtable.
  IUIAutomation = interface(IUnknown)
    ['{30cbe57d-d9d0-452a-ab13-7ac5ac4825ee}']
    function CompareElements(El1, El2: IUIAutomationElement; out Same: longbool): HRESULT; stdcall;
    function CompareRuntimeIds(Id1, Id2: PSafeArray; out Same: longbool): HRESULT; stdcall;
    function GetRootElement(out Root: IUIAutomationElement): HRESULT; stdcall;
    function ElementFromHandle(Wnd: HWND; out Element: IUIAutomationElement): HRESULT; stdcall;
    function ElementFromPoint(Pt: TPoint; out Element: IUIAutomationElement): HRESULT; stdcall;
    function GetFocusedElement(out Element: IUIAutomationElement): HRESULT; stdcall;
    function GetRootElementBuildCache(CacheRequest: Pointer; out Root: IUIAutomationElement): HRESULT; stdcall;
    function ElementFromHandleBuildCache(Wnd: HWND; CacheRequest: Pointer; out Element: IUIAutomationElement): HRESULT; stdcall;
    function ElementFromPointBuildCache(Pt: TPoint; CacheRequest: Pointer; out Element: IUIAutomationElement): HRESULT; stdcall;
    function GetFocusedElementBuildCache(CacheRequest: Pointer; out Element: IUIAutomationElement): HRESULT; stdcall;
    function CreateTreeWalker(Condition: IUIAutomationCondition; out Walker: IUIAutomationTreeWalker): HRESULT; stdcall;
    function get_ControlViewWalker(out Walker: IUIAutomationTreeWalker): HRESULT; stdcall;
    function get_ContentViewWalker(out Walker: IUIAutomationTreeWalker): HRESULT; stdcall;
    function get_RawViewWalker(out Walker: IUIAutomationTreeWalker): HRESULT; stdcall;
    function get_RawViewCondition(out Condition: IUIAutomationCondition): HRESULT; stdcall;
    function get_ControlViewCondition(out Condition: IUIAutomationCondition): HRESULT; stdcall;
    function get_ContentViewCondition(out Condition: IUIAutomationCondition): HRESULT; stdcall;
    function CreateCacheRequest(out CacheRequest: IUnknown): HRESULT; stdcall;
    function CreateTrueCondition(out Condition: IUIAutomationCondition): HRESULT; stdcall;
    function CreateFalseCondition(out Condition: IUIAutomationCondition): HRESULT; stdcall;
    function CreatePropertyCondition(PropertyId: longint; const Value: TVariantArg; out Condition: IUIAutomationCondition): HRESULT; stdcall;
    function CreatePropertyConditionEx(PropertyId: longint; const Value: TVariantArg; Flags: longint; out Condition: IUIAutomationCondition): HRESULT; stdcall;
    function CreateAndCondition(C1, C2: IUIAutomationCondition; out Condition: IUIAutomationCondition): HRESULT; stdcall;
    function CreateAndConditionFromArray(Conditions: PSafeArray; out Condition: IUIAutomationCondition): HRESULT; stdcall;
    function CreateAndConditionFromNativeArray(Conditions: Pointer; Count: integer; out Condition: IUIAutomationCondition): HRESULT; stdcall;
    function CreateOrCondition(C1, C2: IUIAutomationCondition; out Condition: IUIAutomationCondition): HRESULT; stdcall;
    function CreateOrConditionFromArray(Conditions: PSafeArray; out Condition: IUIAutomationCondition): HRESULT; stdcall;
    function CreateOrConditionFromNativeArray(Conditions: Pointer; Count: integer; out Condition: IUIAutomationCondition): HRESULT; stdcall;
    function CreateNotCondition(C: IUIAutomationCondition; out Condition: IUIAutomationCondition): HRESULT; stdcall;
    function AddAutomationEventHandler(EventId: longint; Element: IUIAutomationElement; Scope: longint; CacheRequest: Pointer; Handler: IUnknown): HRESULT; stdcall;
    function RemoveAutomationEventHandler(EventId: longint; Element: IUIAutomationElement; Handler: IUnknown): HRESULT; stdcall;
    function AddPropertyChangedEventHandlerNativeArray(Element: IUIAutomationElement; Scope: longint; CacheRequest: Pointer; Handler: IUnknown;
      Properties: Pointer; Count: integer): HRESULT; stdcall;
    function AddPropertyChangedEventHandler(Element: IUIAutomationElement; Scope: longint; CacheRequest: Pointer; Handler: IUnknown; Properties: PSafeArray): HRESULT; stdcall;
    function RemovePropertyChangedEventHandler(Element: IUIAutomationElement; Handler: IUnknown): HRESULT; stdcall;
    function AddStructureChangedEventHandler(Element: IUIAutomationElement; Scope: longint; CacheRequest: Pointer; Handler: IUnknown): HRESULT; stdcall;
    function RemoveStructureChangedEventHandler(Element: IUIAutomationElement; Handler: IUnknown): HRESULT; stdcall;
    function AddFocusChangedEventHandler(CacheRequest: Pointer; Handler: IUIAutomationFocusChangedEventHandler): HRESULT; stdcall;
    function RemoveFocusChangedEventHandler(Handler: IUIAutomationFocusChangedEventHandler): HRESULT; stdcall;
    // the rest only holds the places for IUIAutomation2
    function RemoveAllEventHandlers: HRESULT; stdcall;
    function IntNativeArrayToSafeArray(Arr: Pointer; Count: integer; out SafeArray: PSafeArray): HRESULT; stdcall;
    function IntSafeArrayToNativeArray(Ints: PSafeArray; out Arr: Pointer; out Count: integer): HRESULT; stdcall;
    function RectToVariant(Rc: Pointer; out Value: TVariantArg): HRESULT; stdcall;
    function VariantToRect(Value: Pointer; out Rc: TRect): HRESULT; stdcall;
    function SafeArrayToRectNativeArray(Rects: PSafeArray; out Arr: Pointer; out Count: integer): HRESULT; stdcall;
    function CreateProxyFactoryEntry(Factory: IUnknown; out Entry: IUnknown): HRESULT; stdcall;
    function get_ProxyFactoryMapping(out Mapping: IUnknown): HRESULT; stdcall;
    function GetPropertyProgrammaticName(PropertyId: longint; out Name: pwidechar): HRESULT; stdcall;
    function GetPatternProgrammaticName(PatternId: longint; out Name: pwidechar): HRESULT; stdcall;
    function PollForPotentialSupportedPatterns(Element: IUIAutomationElement; out Ids, Names: PSafeArray): HRESULT; stdcall;
    function PollForPotentialSupportedProperties(Element: IUIAutomationElement; out Ids, Names: PSafeArray): HRESULT; stdcall;
    function CheckNotSupported(Value: Pointer; out NotSupported: longbool): HRESULT; stdcall;
    function get_ReservedNotSupportedValue(out Value: IUnknown): HRESULT; stdcall;
    function get_ReservedMixedAttributeValue(out Value: IUnknown): HRESULT; stdcall;
    function ElementFromIAccessible(Acc: IUnknown; ChildId: integer; out Element: IUIAutomationElement): HRESULT; stdcall;
    function ElementFromIAccessibleBuildCache(Acc: IUnknown; ChildId: integer; CacheRequest: Pointer; out Element: IUIAutomationElement): HRESULT; stdcall;
  end;

  // Windows 8 and later: how long a program that does not answer is waited for.
  IUIAutomation2 = interface(IUIAutomation)
    ['{34723aff-0c9d-49d0-9896-7ab52df8cd8a}']
    function get_AutoSetFocus(out AutoSetFocus: longbool): HRESULT; stdcall;
    function put_AutoSetFocus(AutoSetFocus: longbool): HRESULT; stdcall;
    function get_ConnectionTimeout(out Ms: DWORD): HRESULT; stdcall;
    function put_ConnectionTimeout(Ms: DWORD): HRESULT; stdcall;
    function get_TransactionTimeout(out Ms: DWORD): HRESULT; stdcall;
    function put_TransactionTimeout(Ms: DWORD): HRESULT; stdcall;
  end;

  TElements = array of IUIAutomationElement;

function VariantClear(var V: TVariantArg): HRESULT; stdcall; external 'oleaut32.dll';
function QueryFullProcessImageNameW(Process: THandle; Flags: DWORD; Name: pwidechar; var Size: DWORD): BOOL; stdcall; external 'kernel32.dll';

type
  TNode = TLoginBox;
  TNodes = array of TNode;

  { TBoxes }

  // The elements behind the boxes reported lately, for either thread.
  TBoxes = class
  private
  class var FLock: TRTLCriticalSection;
  class var FPaths: array of string;
  class var FItems: TElements;
  class var FNext: integer;
  class var FPinned: array of string;
  public
    class constructor Create;
    class destructor Destroy;
    class procedure Keep(const Path: string; Element: IUIAutomationElement);
    // Boxes in use, which make way for no other.
    class procedure Pin(const Paths: array of string);
    class function Find(const Path: string): IUIAutomationElement;
    class procedure Clear;
  end;

class constructor TBoxes.Create;
begin
  InitCriticalSection(FLock);
end;

class destructor TBoxes.Destroy;
begin
  Clear;
  DoneCriticalSection(FLock);
end;

class procedure TBoxes.Keep(const Path: string; Element: IUIAutomationElement);
const
  Most = 1024;
var
  I: integer;
begin
  if (Path = '') or (Element = nil) then
    Exit;
  EnterCriticalSection(FLock);
  try
    for I := 0 to High(FPaths) do
      if FPaths[I] = Path then
      begin
        FItems[I] := Element;
        Exit;
      end;
    if Length(FPaths) < Most then
    begin
      SetLength(FPaths, Length(FPaths) + 1);
      SetLength(FItems, Length(FItems) + 1);
      FNext := High(FPaths);
    end
    else
      for I := 1 to Length(FPinned) do
        if AnsiIndexStr(FPaths[FNext], FPinned) >= 0 then
          FNext := (FNext + 1) mod Most;
    FPaths[FNext] := Path;
    FItems[FNext] := Element;
    FNext := (FNext + 1) mod Most;
  finally
    LeaveCriticalSection(FLock);
  end;
end;

class function TBoxes.Find(const Path: string): IUIAutomationElement;
var
  I: integer;
begin
  Result := nil;
  if Path = '' then
    Exit;
  EnterCriticalSection(FLock);
  try
    for I := 0 to High(FPaths) do
      if FPaths[I] = Path then
        Exit(FItems[I]);
  finally
    LeaveCriticalSection(FLock);
  end;
end;

class procedure TBoxes.Pin(const Paths: array of string);
var
  I: integer;
begin
  EnterCriticalSection(FLock);
  SetLength(FPinned, Length(Paths));
  for I := 0 to High(Paths) do
    FPinned[I] := Paths[I];
  LeaveCriticalSection(FLock);
end;

class procedure TBoxes.Clear;
begin
  EnterCriticalSection(FLock);
  FPaths := nil;
  FItems := nil;
  FPinned := nil;
  FNext := 0;
  LeaveCriticalSection(FLock);
end;

type

  { TA11yBus }

  // UI Automation as seen from one thread, with the same questions as the
  // accessibility bus of Linux. Its elements are agile: one found in the
  // watch's thread (MTA) may be used in the main thread (STA), and back.
  TA11yBus = class
  private
    FAuto: IUIAutomation;
    FWalker: IUIAutomationTreeWalker;
    // only the documents: pages, frames, and what a page calls a document
    FDocs: IUIAutomationTreeWalker;
    function Value(E: IUIAutomationElement; Id: longint; out V: TVariantArg): boolean;
    function StrOf(E: IUIAutomationElement; Id: longint): unicodestring;
    function IntOf(E: IUIAutomationElement; Id: longint): longint;
    function BoolOf(E: IUIAutomationElement; Id: longint): boolean;
    function Condition(Id: longint; Wanted: longint; IsBool: boolean): IUIAutomationCondition;
    function WebOf(E: IUIAutomationElement): boolean;
    function AddressOf(E: IUIAutomationElement): string;
    function LengthOf(E: IUIAutomationElement): integer;
  public
    constructor Create;
    function Connected: boolean;
    function Element(const Node: TNode): IUIAutomationElement;
    // Its place in the list of boxes, kept for later.
    function NodeOf(E: IUIAutomationElement): TNode;
    function ControlType(const Node: TNode): longint;
    function IsPassword(const Node: TNode): boolean;
    function Parent(const Node: TNode): TNode;
    // The nearest document around it, which may be a part of a page.
    function DocumentOf(const Node: TNode): TNode;
    // in small letters
    function Name(const Node: TNode): string;
    function Words(const Node: TNode): string;
    function IsWeb(const Node: TNode): boolean;
    // A web page, not the pages some browsers make their own windows of.
    function IsPage(const Node: TNode): boolean;
    function IsDesktop(const Node: TNode): boolean;
    function PageURL(Node: TNode; out OnWebPage: boolean): string;
    function Bounds(const Node: TNode): TRect;
    function ProcessID(const Node: TNode): longint;
    function HasFocus(const Node: TNode): boolean;
    function IsSelected(const Node: TNode): boolean;
    // The tab in front among those below it, or nothing.
    function SelectedTab(const Node: TNode): TNode;
    // How many characters are in a box, or -1 when it is gone.
    function TextLength(const Node: TNode): integer;
    function DotCount(const Node: TNode): integer;
    // never of a password box
    function Text(const Node: TNode): string;
    // The boxes one can type in on a page, in its order. Those in its frames
    // belong to somebody else.
    function Boxes(const Page: TNode): TNodes;
    function HasPasswordBox(const Node: TNode): boolean;
    function Focus(const Node: TNode): boolean;
    // What the page says about a box, without what is in it.
    function ReadBox(E: IUIAutomationElement): TFormBox;
    // Fills in the choices of a drop-down, and whether one was chosen.
    procedure ReadChoices(E: IUIAutomationElement; var Box: TFormBox);
    function ChoicesOf(E: IUIAutomationElement): TElements;
    // The pages around it, the innermost first. A part of a page that calls
    // itself a document has no address and is left out.
    function PagesAround(E: IUIAutomationElement): TElements;
    // The form around it on the same page, or nil.
    function FormAround(E: IUIAutomationElement): IUIAutomationElement;
    function SameElement(A, B: IUIAutomationElement): boolean;
    function RectOf(E: IUIAutomationElement): TRect;
    // Whether the box is what a click there would hit.
    function IsOnTop(E: IUIAutomationElement; const Point: TPoint): boolean;
    property Auto: IUIAutomation read FAuto;
  end;

constructor TA11yBus.Create;
var
  Auto2: IUIAutomation2;
begin
  inherited Create;
  // a browser that hangs is given up on soon
  if Succeeded(CoCreateInstance(CLSID_CUIAutomation8, nil, CLSCTX_INPROC_SERVER, IUIAutomation2, Auto2)) then
  begin
    Auto2.put_ConnectionTimeout(ReplyMs);
    Auto2.put_TransactionTimeout(ReplyMs);
    FAuto := Auto2;
  end
  else if Failed(CoCreateInstance(CLSID_CUIAutomation, nil, CLSCTX_INPROC_SERVER, IUIAutomation, FAuto)) then
    FAuto := nil;
  if (FAuto = nil) or Failed(FAuto.get_RawViewWalker(FWalker)) or Failed(FAuto.CreateTreeWalker(Condition(UIA_ControlTypePropertyId,
    UIA_DocumentControlTypeId, False), FDocs)) then
    FWalker := nil;
end;

function TA11yBus.Connected: boolean;
begin
  Result := (FAuto <> nil) and (FWalker <> nil) and (FDocs <> nil);
end;

function TA11yBus.Element(const Node: TNode): IUIAutomationElement;
begin
  Result := TBoxes.Find(Node.Path);
end;

function TA11yBus.NodeOf(E: IUIAutomationElement): TNode;
var
  Ids: PSafeArray;
  Low, High, I: longint;
  Data: PLongint;
begin
  Result := Default(TNode);
  Ids := nil;
  if (E = nil) or Failed(E.GetRuntimeId(Ids)) or (Ids = nil) then
    Exit;
  Result.Bus := IntToStr(IntOf(E, UIA_ProcessIdPropertyId));
  if Succeeded(SafeArrayGetLBound(Ids, 1, Low)) and Succeeded(SafeArrayGetUBound(Ids, 1, High)) and Succeeded(SafeArrayAccessData(Ids, Pointer(Data))) then
  begin
    Result.Path := Result.Bus + ':';
    for I := 0 to High - Low do
      Result.Path := Result.Path + IntToStr(Data[I]) + '.';
    SafeArrayUnaccessData(Ids);
  end;
  SafeArrayDestroy(Ids);
  TBoxes.Keep(Result.Path, E);
end;

function TA11yBus.Value(E: IUIAutomationElement; Id: longint; out V: TVariantArg): boolean;
begin
  FillChar(V, SizeOf(V), 0);
  Result := (E <> nil) and Succeeded(E.GetCurrentPropertyValue(Id, V));
end;

function TA11yBus.StrOf(E: IUIAutomationElement; Id: longint): unicodestring;
var
  V: TVariantArg;
begin
  Result := '';
  if not Value(E, Id, V) then
    Exit;
  if (V.vt = VT_BSTR) and (V.bstrVal <> nil) then
    Result := unicodestring(pwidechar(V.bstrVal));
  VariantClear(V);
end;

function TA11yBus.IntOf(E: IUIAutomationElement; Id: longint): longint;
var
  V: TVariantArg;
begin
  Result := 0;
  if not Value(E, Id, V) then
    Exit;
  if V.vt = VT_I4 then
    Result := V.lVal;
  VariantClear(V);
end;

function TA11yBus.BoolOf(E: IUIAutomationElement; Id: longint): boolean;
var
  V: TVariantArg;
begin
  Result := False;
  if not Value(E, Id, V) then
    Exit;
  Result := (V.vt = VT_BOOL) and V.vbool;
  VariantClear(V);
end;

function TA11yBus.Condition(Id: longint; Wanted: longint; IsBool: boolean): IUIAutomationCondition;
var
  V: TVariantArg;
begin
  FillChar(V, SizeOf(V), 0);
  if IsBool then
  begin
    V.vt := VT_BOOL;
    V.vbool := Wanted <> 0;
  end
  else
  begin
    V.vt := VT_I4;
    V.lVal := Wanted;
  end;
  if (FAuto = nil) or Failed(FAuto.CreatePropertyCondition(Id, V, Result)) then
    Result := nil;
end;

function TA11yBus.ControlType(const Node: TNode): longint;
begin
  Result := IntOf(Element(Node), UIA_ControlTypePropertyId);
end;

function TA11yBus.IsPassword(const Node: TNode): boolean;
begin
  Result := BoolOf(Element(Node), UIA_IsPasswordPropertyId);
end;

function TA11yBus.Parent(const Node: TNode): TNode;
var
  E, Up: IUIAutomationElement;
begin
  Result := Default(TNode);
  E := Element(Node);
  if Connected and (E <> nil) and Succeeded(FWalker.GetParentElement(E, Up)) and (Up <> nil) then
    Result := NodeOf(Up);
end;

function TA11yBus.DocumentOf(const Node: TNode): TNode;
var
  E, Doc: IUIAutomationElement;
begin
  Result := Default(TNode);
  E := Element(Node);
  if Connected and (E <> nil) and Succeeded(FDocs.GetParentElement(E, Doc)) and (Doc <> nil) then
    Result := NodeOf(Doc);
end;

function TA11yBus.Name(const Node: TNode): string;
begin
  Result := LowerCase(UTF8Encode(StrOf(Element(Node), UIA_NamePropertyId)));
end;

// What a page calls a box: its id, and what is written in it before anything
// was typed.
function TA11yBus.Words(const Node: TNode): string;
var
  E: IUIAutomationElement;
begin
  E := Element(Node);
  Result := LowerCase(UTF8Encode(StrOf(E, UIA_AutomationIdPropertyId) + ' ' + StrOf(E, UIA_HelpTextPropertyId))) + ' ';
end;

// Chromium's browsers and Firefox
function TA11yBus.WebOf(E: IUIAutomationElement): boolean;
var
  Framework: unicodestring;
begin
  Framework := LowerCase(StrOf(E, UIA_FrameworkIdPropertyId));
  Result := (Framework = 'chrome') or (Framework = 'gecko');
end;

function TA11yBus.IsWeb(const Node: TNode): boolean;
begin
  Result := WebOf(Element(Node));
end;

// The name of the file a program runs from, in small letters.
function ExeOf(ID: DWORD): string;
var
  Process: THandle;
  Buf: array[0..MAX_PATH] of widechar;
  Size: DWORD;
begin
  Result := '';
  Process := OpenProcess($1000 {PROCESS_QUERY_LIMITED_INFORMATION}, False, ID);
  if Process = 0 then
    Exit;
  Size := MAX_PATH;
  if QueryFullProcessImageNameW(Process, 0, @Buf[0], Size) then
    Result := LowerCase(ExtractFileName(UTF8Encode(unicodestring(pwidechar(@Buf[0])))));
  CloseHandle(Process);
end;

// The keyboard Windows puts on the screen when a box is touched.
function IsTouchKeyboard(ID: DWORD): boolean;
begin
  case ExeOf(ID) of
    'textinputhost.exe', 'tabtip.exe', 'windowsinternal.composableshell.experiences.textinput.inputapp.exe': Result := True;
    else
      Result := False;
  end;
end;

// What a document tells as its address, if it looks like one.
function TA11yBus.AddressOf(E: IUIAutomationElement): string;
begin
  Result := UTF8Encode(StrOf(E, UIA_ValueValuePropertyId));
  if Pos('://', Result) = 0 then
    Result := ''
  else if Pos('steamloopback', Result) > 0 then
    Result := ProgramPage(Result, ExeOf(IntOf(E, UIA_ProcessIdPropertyId)));
end;

function PageAddress(const Address: string): boolean;
begin
  Result := StartsText('http', Address) or StartsText('file:', Address);
end;

// Vivaldi's own window is a page, with the pages of its tabs on it.
function BrowserAddress(const Address: string): boolean;
begin
  Result := AnsiMatchText(Copy(Address, 1, Pos(':', Address) - 1), ['chrome', 'chrome-extension', 'chrome-untrusted', 'edge', 'brave',
    'vivaldi', 'opera', 'moz-extension', 'resource']);
end;

function TA11yBus.IsPage(const Node: TNode): boolean;
var
  E: IUIAutomationElement;
begin
  E := Element(Node);
  Result := WebOf(E) and PageAddress(UTF8Encode(StrOf(E, UIA_ValueValuePropertyId)));
end;

function TA11yBus.IsDesktop(const Node: TNode): boolean;
begin
  Result := StrOf(Element(Node), UIA_ClassNamePropertyId) = '#32769';
end;

// The address of the page a control is on. Only the outermost page says for
// sure, as anything on it can call itself a document and tell an address. A
// frame's own address counts when it is of the same site; one of another site
// gets nothing. Frames without an address belong to the page that made them.
function TA11yBus.PageURL(Node: TNode; out OnWebPage: boolean): string;
var
  E, Doc: IUIAutomationElement;
  I: integer;
  Own, Top: string;
begin
  Result := '';
  OnWebPage := False;
  E := Element(Node);
  if not Connected or (E = nil) then
    Exit;
  Own := '';
  Top := '';
  for I := 1 to 100 do
  begin
    Doc := nil;
    if Failed(FDocs.GetParentElement(E, Doc)) or (Doc = nil) then
      Break;
    E := Doc;
    if not WebOf(E) then
      Continue;
    if BrowserAddress(AddressOf(E)) then
      Break;
    OnWebPage := True;
    Top := AddressOf(E);
    if Own = '' then
      Own := Top;
  end;
  Result := FrameURL(Own, Top);
end;

function TA11yBus.Bounds(const Node: TNode): TRect;
begin
  Result := RectOf(Element(Node));
end;

function TA11yBus.RectOf(E: IUIAutomationElement): TRect;
var
  V: TVariantArg;
  Data: PDouble;
  Low, High: longint;
begin
  Result := Types.Rect(0, 0, 0, 0);
  if not Value(E, UIA_BoundingRectanglePropertyId, V) then
    Exit;
  if (V.vt = VT_ARRAY or VT_R8) and (V.parray <> nil) and Succeeded(SafeArrayGetLBound(V.parray, 1, Low)) and Succeeded(SafeArrayGetUBound(V.parray, 1, High)) and
    (High - Low = 3) and Succeeded(SafeArrayAccessData(V.parray, Pointer(Data))) then
  begin
    Result := ReportedPlace(Data[0], Data[1], Data[2], Data[3]);
    SafeArrayUnaccessData(V.parray);
  end;
  VariantClear(V);
end;

function TA11yBus.ProcessID(const Node: TNode): longint;
begin
  Result := IntOf(Element(Node), UIA_ProcessIdPropertyId);
end;

function TA11yBus.HasFocus(const Node: TNode): boolean;
begin
  Result := BoolOf(Element(Node), UIA_HasKeyboardFocusPropertyId);
end;

function TA11yBus.IsSelected(const Node: TNode): boolean;
begin
  Result := BoolOf(Element(Node), UIA_SelectionItemIsSelectedPropertyId);
end;

// The browser's tab strip comes before the page; a tab on a page does not count.
function TA11yBus.SelectedTab(const Node: TNode): TNode;
var
  E, Tab, Doc: IUIAutomationElement;
  Both: IUIAutomationCondition;
begin
  Result := Default(TNode);
  E := Element(Node);
  if not Connected or (E = nil) or Failed(FAuto.CreateAndCondition(Condition(UIA_ControlTypePropertyId, UIA_TabItemControlTypeId, False),
    Condition(UIA_SelectionItemIsSelectedPropertyId, 1, True), Both)) or Failed(E.FindFirst(TreeScope_Descendants, Both, Tab)) or (Tab = nil) then
    Exit;
  Doc := nil;
  if Succeeded(FDocs.GetParentElement(Tab, Doc)) and (Doc <> nil) and WebOf(Doc) and PageAddress(AddressOf(Doc)) then
    Exit;
  Result := NodeOf(Tab);
end;

// The characters of a box, counted and wiped.
function TA11yBus.LengthOf(E: IUIAutomationElement): integer;
var
  V: TVariantArg;
begin
  Result := -1;
  if not Value(E, UIA_ValueValuePropertyId, V) then
    Exit;
  if V.vt = VT_BSTR then
  begin
    Result := 0;
    if V.bstrVal <> nil then
    begin
      Result := SysStringLen(V.bstrVal);
      FillChar(V.bstrVal^, Result * SizeOf(widechar), 0);
    end;
  end;
  VariantClear(V);
end;

// Of a password box the browser tells as many dots as there are characters.
function TA11yBus.TextLength(const Node: TNode): integer;
var
  E: IUIAutomationElement;
begin
  E := Element(Node);
  Result := LengthOf(E);
  // Firefox tells it only as text
  if (Result <= 0) and BoolOf(E, UIA_IsPasswordPropertyId) then
    Result := Max(Result, DotCount(Node));
end;

// How many characters the text of a box has. What they are is wiped unread.
function TA11yBus.DotCount(const Node: TNode): integer;
var
  E: IUIAutomationElement;
  Pattern: IUnknown;
  Texts: IUIAutomationTextPattern;
  Range: IUIAutomationTextRange;
  Chars: pwidechar;
begin
  Result := -1;
  Chars := nil;
  E := Element(Node);
  if (E = nil) or Failed(E.GetCurrentPattern(UIA_TextPatternId, Pattern)) or not Supports(Pattern, IUIAutomationTextPattern, Texts) or
    Failed(Texts.get_DocumentRange(Range)) or (Range = nil) or Failed(Range.GetText(-1, Chars)) then
    Exit;
  Result := 0;
  if Chars <> nil then
  begin
    Result := SysStringLen(Chars);
    FillChar(Chars^, Result * SizeOf(widechar), 0);
    SysFreeString(Chars);
  end;
end;

function TA11yBus.Text(const Node: TNode): string;
const
  Most = 200;
var
  E: IUIAutomationElement;
begin
  Result := '';
  E := Element(Node);
  if BoolOf(E, UIA_IsPasswordPropertyId) then
    Exit;
  Result := Trim(UTF8Encode(Copy(StrOf(E, UIA_ValueValuePropertyId), 1, Most)));
end;

function TA11yBus.Boxes(const Page: TNode): TNodes;
var
  Found: IUIAutomationElementArray;
  Root, E, Doc: IUIAutomationElement;
  Count, I: integer;
  Same: longbool;
begin
  Result := nil;
  Root := Element(Page);
  if not Connected or (Root = nil) or Failed(Root.FindAll(TreeScope_Descendants, Condition(UIA_ControlTypePropertyId, UIA_EditControlTypeId, False), Found)) or
    (Found = nil) or Failed(Found.get_Length(Count)) then
    Exit;
  for I := 0 to Count - 1 do
  begin
    E := nil;
    Doc := nil;
    if Succeeded(Found.GetElement(I, E)) and (E <> nil) and Succeeded(FDocs.GetParentElement(E, Doc)) and (Doc <> nil) and
      Succeeded(FAuto.CompareElements(Doc, Root, Same)) and Same then
      Insert(NodeOf(E), Result, Length(Result));
  end;
end;

function TA11yBus.HasPasswordBox(const Node: TNode): boolean;
var
  E, Found: IUIAutomationElement;
begin
  E := Element(Node);
  Result := Connected and (E <> nil) and Succeeded(E.FindFirst(TreeScope_Descendants, Condition(UIA_IsPasswordPropertyId, 1, True), Found)) and (Found <> nil);
end;

function TA11yBus.Focus(const Node: TNode): boolean;
var
  E: IUIAutomationElement;
  Start: QWord;
begin
  Result := False;
  E := Element(Node);
  if (E = nil) or Failed(E.SetFocus) then
    Exit;
  Start := GetTickCount64;
  repeat
    if BoolOf(E, UIA_HasKeyboardFocusPropertyId) then
      Exit(True);
    Sleep(20);
  until GetTickCount64 - Start > 1000;
end;

function TA11yBus.SameElement(A, B: IUIAutomationElement): boolean;
var
  Same: longbool;
begin
  Result := (A <> nil) and (B <> nil) and Succeeded(FAuto.CompareElements(A, B, Same)) and Same;
end;

function TA11yBus.ReadBox(E: IUIAutomationElement): TFormBox;
begin
  Result := Default(TFormBox);
  case IntOf(E, UIA_ControlTypePropertyId) of
    UIA_EditControlTypeId: if BoolOf(E, UIA_IsPasswordPropertyId) then
        Result.Kind := bkPassword
      else
        Result.Kind := bkText;
    UIA_ComboBoxControlTypeId: Result.Kind := bkChoice;
    else
      Result.Kind := bkOther;
  end;
  // the name a page gives a box for sending is not told here, nor how much it takes
  Result.Name := UTF8Encode(StrOf(E, UIA_NamePropertyId));
  Result.Hint := Trim(UTF8Encode(StrOf(E, UIA_HelpTextPropertyId) + ' ' + StrOf(E, UIA_FullDescriptionPropertyId)));
  Result.HtmlID := UTF8Encode(StrOf(E, UIA_AutomationIdPropertyId));
  Result.ReadOnly := not BoolOf(E, UIA_IsEnabledPropertyId) or ((Result.Kind <> bkChoice) and BoolOf(E, UIA_ValueIsReadOnlyPropertyId));
end;

function TA11yBus.ChoicesOf(E: IUIAutomationElement): TElements;
var
  Found: IUIAutomationElementArray;
  Item: IUIAutomationElement;
  Count, I: integer;
begin
  Result := nil;
  if (E = nil) or Failed(E.FindAll(TreeScope_Descendants, Condition(UIA_ControlTypePropertyId, UIA_ListItemControlTypeId, False), Found)) or
    (Found = nil) or Failed(Found.get_Length(Count)) then
    Exit;
  for I := 0 to Count - 1 do
  begin
    Item := nil;
    if Failed(Found.GetElement(I, Item)) or (Item = nil) then
      Exit(nil);   // the places would be wrong
    Insert(Item, Result, Length(Result));
  end;
end;

procedure TA11yBus.ReadChoices(E: IUIAutomationElement; var Box: TFormBox);
const
  MostChoices = 400;
var
  Items: TElements;
  I: integer;
begin
  Items := ChoicesOf(E);
  if Length(Items) > MostChoices then
    Exit;
  SetLength(Box.Choices, Length(Items));
  for I := 0 to High(Items) do
  begin
    Box.Choices[I] := UTF8Encode(StrOf(Items[I], UIA_NamePropertyId));
    // the first one is chosen until somebody chooses
    if (I > 0) and BoolOf(Items[I], UIA_SelectionItemIsSelectedPropertyId) then
      Box.Filled := True;
  end;
end;

function TA11yBus.PagesAround(E: IUIAutomationElement): TElements;
var
  Doc: IUIAutomationElement;
  Address: string;
  I: integer;
begin
  Result := nil;
  if not Connected then
    Exit;
  for I := 1 to 100 do
  begin
    Doc := nil;
    if (E = nil) or Failed(FDocs.GetParentElement(E, Doc)) or (Doc = nil) then
      Break;
    E := Doc;
    if not WebOf(E) then
      Continue;
    Address := AddressOf(E);
    if BrowserAddress(Address) then
      Break;
    if (Address <> '') or (StrOf(E, UIA_ValueValuePropertyId) = 'about:blank') or (StrOf(E, UIA_ValueValuePropertyId) = 'about:srcdoc') then
      Insert(E, Result, Length(Result));
  end;
end;

function TA11yBus.FormAround(E: IUIAutomationElement): IUIAutomationElement;
var
  Up: IUIAutomationElement;
  I: integer;
begin
  Result := nil;
  for I := 1 to 60 do
  begin
    Up := nil;
    if (E = nil) or Failed(FWalker.GetParentElement(E, Up)) or (Up = nil) or (IntOf(Up, UIA_ControlTypePropertyId) = UIA_DocumentControlTypeId) then
      Exit;
    if StrOf(Up, UIA_AriaRolePropertyId) = 'form' then
      Exit(Up);
    E := Up;
  end;
end;

function TA11yBus.IsOnTop(E: IUIAutomationElement; const Point: TPoint): boolean;
var
  Hit, Up: IUIAutomationElement;
  I: integer;
begin
  Result := False;
  if BoolOf(E, UIA_IsOffscreenPropertyId) or Failed(FAuto.ElementFromPoint(Point, Hit)) then
    Exit;
  // it may be something in the box
  for I := 1 to 4 do
  begin
    if SameElement(Hit, E) then
      Exit(True);
    Up := nil;
    if (Hit = nil) or Failed(FWalker.GetParentElement(Hit, Up)) then
      Exit;
    Hit := Up;
  end;
end;

threadvar
  ThreadBus: TA11yBus;

// One for each thread, made when first needed. The watch's thread brings its own.
function BusOfThread: TA11yBus;
begin
  if ThreadBus = nil then
    ThreadBus := TA11yBus.Create;
  Result := ThreadBus;
end;

// Our own master password box, in this copy or another one.
function IsAgneta(ProcessID: longint): boolean;
begin
  Result := (DWORD(ProcessID) = GetCurrentProcessId) or ((ProcessID <> 0) and (ExeOf(ProcessID) = ExeOf(GetCurrentProcessId)));
end;

function WordsOf(Bus: TA11yBus; const Node: TNode): string;
begin
  Result := Bus.Words(Node);
end;

function IsTextBox(Bus: TA11yBus; const Node: TNode): boolean;
begin
  Result := Bus.ControlType(Node) = UIA_EditControlTypeId;
end;

function Describe(Bus: TA11yBus; E: IUIAutomationElement): TLoginField;
var
  Form: TLoginForm;
  Node: TNode;
  Words: string;
  Edit: boolean;
begin
  Result := Default(TLoginField);
  Node := Bus.NodeOf(E);
  Result.Box := Node;
  Result.ProcessID := Bus.ProcessID(Node);
  if (Node.Path = '') or IsAgneta(Result.ProcessID) then
    Exit;
  Words := WordsOf(Bus, Node);
  Edit := IsTextBox(Bus, Node);
  // what is written at the box, when its own names say nothing
  if Edit and (RankOf(' ' + Words) = 0) then
    Words := Words + Bus.Name(Node) + ' ';
  if Edit and Bus.IsPassword(Node) then
    Result.Kind := lfPassword
  else if Edit and ForUserName(Words) then
    Result.Kind := lfUserName;
  if Edit and (Result.Kind <> lfPassword) then
    Result.NameRank := RankOf(' ' + Words);
  if Edit and (Result.Kind <> lfPassword) and (Result.NameRank = 0) and ForCode(Words) then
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
var
  Bus: TA11yBus;
  Page: TNode;
  Boxes: TNodes;
  Passwords: array of boolean;
  I, Here: integer;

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
    Result := not R.IsEmpty and (R.Top <= Field.Bounds.Bottom) and (Field.Bounds.Top - R.Bottom < 3 * Field.Bounds.Height);
  end;

  function IsPassword(Index: integer): boolean;
  begin
    Result := (Index <= High(Boxes)) and Passwords[Index];
  end;

  function ForPresent(const Words: string): boolean;
  begin
    Result := (Pos('current', Words) > 0) or (Pos('old', Words) > 0);
  end;

begin
  inherited Create;
  Bus := BusOfThread;
  FBus := Bus;
  if Field.Kind = lfPassword then
  begin
    Password := Field.Box;
    New := Field.Box;
  end
  else
    User := Field.Box;
  if not Bus.Connected or not Field.OnWebPage or (Bus.Element(Field.Box) = nil) then
    Exit;
  Page := Bus.DocumentOf(Field.Box);
  if Page.Path = '' then
    Exit;
  Boxes := Bus.Boxes(Page);
  Passwords := nil;
  SetLength(Passwords, Length(Boxes));
  Here := -1;
  for I := 0 to High(Boxes) do
  begin
    Passwords[I] := Bus.IsPassword(Boxes[I]);
    if Boxes[I].Path = Field.Box.Path then
      Here := I;
  end;
  if Here < 0 then
    Exit;
  if Field.Kind = lfPassword then
  begin
    // with another password next to it this is for making or changing one
    if (Here > 0) and not Passwords[Here - 1] and not IsPassword(Here + 1) and MayBeUser(Boxes[Here - 1]) then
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
      if Passwords[I] then
      begin
        Password := Boxes[I];
        Break;
      end;
end;

function TLoginForm.Focus(const Box: TLoginBox): boolean;
begin
  Result := (Box.Path <> '') and TA11yBus(FBus).Focus(Box);
end;

function TLoginForm.HasFocus(const Box: TLoginBox): boolean;
begin
  Result := (Box.Path <> '') and TA11yBus(FBus).HasFocus(Box);
end;

function TLoginForm.WaitForText(const Box: TLoginBox; Length: integer): integer;
var
  Start: QWord;
begin
  Start := GetTickCount64;
  Result := TA11yBus(FBus).TextLength(Box);
  while (Result <> Length) and (Result >= 0) and (GetTickCount64 - Start <= 1500) do
  begin
    Sleep(10);
    Result := TA11yBus(FBus).TextLength(Box);
  end;
end;

{ TWebForm }

// The address of the innermost page that has one of its own. What a frame
// tells is not for sure: the page around it could have made that up.
function AddressIn(Bus: TA11yBus; const Pages: TElements): string;
var
  E: IUIAutomationElement;
begin
  for E in Pages do
  begin
    Result := Bus.AddressOf(E);
    if Result <> '' then
      Exit;
  end;
  Result := '';
end;

procedure TWebForm.Read(const Box: TLoginBox);
const
  MostBoxes = 200;
  MostMs = 1500;
var
  Bus: TA11yBus;
  Top, E, Form: IUIAutomationElement;
  Pages, Forms, Frames: TElements;
  Either: IUIAutomationCondition;
  Found: IUIAutomationElementArray;
  Count, I, J, Outer: integer;
  Start: QWord;
  B: TFormBox;
  Node: TNode;
  TopURL: string;

// Its number in the list, from 1 on; 0 for nil.
  function NumberIn(var List: TElements; Item: IUIAutomationElement): integer;
  begin
    if Item = nil then
      Exit(0);
    for Result := 1 to Length(List) do
      if Bus.SameElement(List[Result - 1], Item) then
        Exit;
    Insert(Item, List, Length(List));
    Result := Length(List);
  end;

begin
  Bus := BusOfThread;
  FBus := Bus;
  Pages := Bus.PagesAround(Bus.Element(Box));
  if Pages = nil then
    Exit;
  Top := Pages[High(Pages)];
  TopURL := Bus.AddressOf(Top);
  if Failed(Bus.Auto.CreateOrCondition(Bus.Condition(UIA_ControlTypePropertyId, UIA_EditControlTypeId, False),
    Bus.Condition(UIA_ControlTypePropertyId, UIA_ComboBoxControlTypeId, False), Either)) or Failed(Top.FindAll(TreeScope_Descendants, Either, Found)) or
    (Found = nil) or Failed(Found.get_Length(Count)) then
    Exit;
  Start := GetTickCount64;
  Forms := nil;
  Frames := nil;
  for I := 0 to Min(Count, MostBoxes) - 1 do
  begin
    if GetTickCount64 - Start > MostMs then
      Break;
    E := nil;
    if Failed(Found.GetElement(I, E)) or (E = nil) then
      Continue;
    Node := Bus.NodeOf(E);
    Pages := Bus.PagesAround(E);
    if (Node.Path = '') or (Pages = nil) then
      Continue;
    B := Bus.ReadBox(E);
    if B.Kind = bkChoice then
      Bus.ReadChoices(E, B)
    else
      B.Filled := Bus.TextLength(Node) > 0;
    Form := Bus.FormAround(E);
    B.Form := NumberIn(Forms, Form);
    Outer := B.Form;
    if not Bus.SameElement(Pages[0], Top) then
    begin
      B.Frame := NumberIn(Frames, Pages[0]);
      // the form on the outermost page the frame is in
      Form := nil;
      if Length(Pages) > 1 then
        Form := Bus.FormAround(Pages[High(Pages) - 1]);
      Outer := NumberIn(Forms, Form);
    end;
    B.URL := AddressIn(Bus, Pages);
    B.TopURL := TopURL;
    B.Hidden := not CanBeSeen(Bus.RectOf(E), Bus.RectOf(Pages[0]));
    for J := 1 to High(Pages) do
      B.Hidden := B.Hidden or not CanBeSeen(Bus.RectOf(Pages[J - 1]), Bus.RectOf(Pages[J]));
    if Node.Path = Box.Path then
      Here := Length(Boxes);
    Add(B, Node, Outer);
  end;
end;

function TWebForm.ReadAgain(Index: integer; Visible: boolean; out Box: TFormBox): boolean;
const
  PatienceMs = 700;
  HitsNeeded = 3;
var
  Bus: TA11yBus;
  E, Page: IUIAutomationElement;
  Pages: TElements;
  Place: TRect;
  Start: QWord;
  Hits: integer;
  Seen: boolean;
begin
  Box := Default(TFormBox);
  Bus := TA11yBus(FBus);
  E := Bus.Element(Places[Index]);
  Pages := Bus.PagesAround(E);
  if Pages = nil then
    Exit(False);
  Box := Bus.ReadBox(E);
  if Box.Kind = bkOther then
    Exit(False);
  Box.Form := Boxes[Index].Form;
  Box.Frame := Boxes[Index].Frame;
  Box.URL := AddressIn(Bus, Pages);
  Box.TopURL := Bus.AddressOf(Pages[High(Pages)]);
  if Box.Kind = bkChoice then
    Bus.ReadChoices(E, Box)
  else
    Box.Filled := Bus.TextLength(Places[Index]) > 0;
  Result := True;
  if not Visible then
    Exit;
  Start := GetTickCount64;
  Hits := 0;
  repeat
    Place := Bus.RectOf(E);
    Seen := True;
    for Page in Pages do
      Seen := Seen and InSight(Place, Bus.RectOf(Page));
    if Seen and Bus.IsOnTop(E, Place.CenterPoint) then
      Inc(Hits)
    else
      Hits := 0;
    if Hits = HitsNeeded then
      Exit;
    // the page may still be scrolling there
    Sleep(30);
  until GetTickCount64 - Start > PatienceMs;
  Box.Hidden := True;
end;

function TWebForm.Choose(Index, Choice: integer): boolean;
const
  PatienceMs = 1000;
var
  Bus: TA11yBus;
  Items: TElements;
  Pattern: IUnknown;
  Item: IUIAutomationSelectionItemPattern;
  Start: QWord;
begin
  Result := False;
  Bus := TA11yBus(FBus);
  Items := Bus.ChoicesOf(Bus.Element(Places[Index]));
  if (Choice < 0) or (Choice > High(Items)) or (UTF8Encode(Bus.StrOf(Items[Choice], UIA_NamePropertyId)) <> Boxes[Index].Choices[Choice]) or
    Failed(Items[Choice].GetCurrentPattern(UIA_SelectionItemPatternId, Pattern)) or not Supports(Pattern, IUIAutomationSelectionItemPattern, Item) or Failed(Item.Select) then
    Exit;
  Start := GetTickCount64;
  repeat
    if Bus.BoolOf(Items[Choice], UIA_SelectionItemIsSelectedPropertyId) then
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
  // anything shorter was no password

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

// The outermost page something is on, frames and all, and the browser window
// around it. There is none when another tab is in front, or when the page was
// left: its boxes then lead nowhere.
function TFormNotes.PageOf(Node: TLoginBox; out Window: TLoginBox): TLoginBox;
var
  I: integer;
  T: longint;
  Top: TLoginBox;
begin
  Result := Default(TLoginBox);
  Window := Default(TLoginBox);
  Top := Default(TLoginBox);
  for I := 1 to 100 do
  begin
    if Node.Path = '' then
      Exit;
    T := FBus.ControlType(Node);
    if (T = UIA_DocumentControlTypeId) and FBus.IsPage(Node) then
    begin
      Result := Node;
      Top := Default(TLoginBox);
    end
    else if Result.Path <> '' then
    begin
      // the window right below the desktop
      if FBus.IsDesktop(Node) then
      begin
        Window := Top;
        Exit;
      end;
      Top := Node;
    end;
    Node := FBus.Parent(Node);
  end;
end;

// The tab in front in a browser window, or nothing when it has no tabs.
function TFormNotes.SelectedTab(const Window: TLoginBox): TLoginBox;
begin
  Result := Default(TLoginBox);
  if Window.Path <> '' then
    Result := FBus.SelectedTab(Window);
end;

// Whether the page with the form was left, or took the form away. It is still
// there when only another tab came in front.
function TFormNotes.FormGone: boolean;
var
  Window: TLoginBox;
begin
  if PageOf(FBox, Window).Path <> FPage.Path then
    Exit(True);
  Result := (Window.Path = '') and ((FTab.Path = '') or FBus.IsSelected(FTab));
end;

// Whether the page that is there now has a box for a password.
function TFormNotes.AsksPassword: boolean;
var
  Page, Window: TNode;
begin
  Page := PageOf(FLast, Window);
  Result := (Window.Path <> '') and FBus.HasPasswordBox(Page);
end;

procedure TFormNotes.Look;
var
  Tick: QWord;
  Place: TRect;
begin
  Tick := GetTickCount64;
  TBoxes.Pin([FName.Box.Path, FBox.Path, FPage.Path, FTab.Path, FLast.Path]);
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
    // a password that is shown is read no more
    if FBus.IsPassword(FBox) then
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

type

  { TFocusNews }

  // Told by UI Automation, in a thread of its own, where the focus went.
  TFocusNews = class(TInterfacedObject, IUIAutomationFocusChangedEventHandler)
  private
    FLock: TRTLCriticalSection;
    FLatest: IUIAutomationElement;
    FWake: THandle;
  public
    constructor Create;
    destructor Destroy; override;
    function HandleFocusChangedEvent(Sender: IUIAutomationElement): HRESULT; stdcall;
    // The element that got the focus last, once.
    function Take: IUIAutomationElement;
    property Wake: THandle read FWake;
  end;

constructor TFocusNews.Create;
begin
  inherited Create;
  InitCriticalSection(FLock);
  FWake := CreateEvent(nil, False, False, nil);
end;

destructor TFocusNews.Destroy;
begin
  FLatest := nil;
  CloseHandle(FWake);
  DoneCriticalSection(FLock);
  inherited Destroy;
end;

function TFocusNews.HandleFocusChangedEvent(Sender: IUIAutomationElement): HRESULT; stdcall;
var
  V: TVariantArg;
begin
  // the box keeps the focus while the keyboard on the screen comes up for it
  FillChar(V, SizeOf(V), 0);
  if (Sender <> nil) and Succeeded(Sender.GetCurrentPropertyValue(UIA_ProcessIdPropertyId, V)) and (V.vt = VT_I4) and IsTouchKeyboard(V.lVal) then
    Exit(S_OK);
  EnterCriticalSection(FLock);
  FLatest := Sender;
  LeaveCriticalSection(FLock);
  SetEvent(FWake);
  Result := S_OK;
end;

function TFocusNews.Take: IUIAutomationElement;
begin
  EnterCriticalSection(FLock);
  Result := FLatest;
  FLatest := nil;
  LeaveCriticalSection(FLock);
end;

// The body of the watch's thread.
procedure WatchFocus(Watch: TLoginWatch);
var
  Bus: TA11yBus;
  Notes: TFormNotes;
  News: TFocusNews;
  Handler: IUIAutomationFocusChangedEventHandler;
  Field: TLoginField;
  Node: TNode;
  E: IUIAutomationElement;
  Added: boolean;
begin
  if Failed(CoInitializeEx(nil, COINIT_MULTITHREADED)) then
    Exit;
  Bus := TA11yBus.Create;
  ThreadBus := Bus;
  Notes := TFormNotes.Create(Bus, Watch);
  News := TFocusNews.Create;
  Handler := News;
  Added := False;
  try
    Added := Bus.Connected and Succeeded(Bus.Auto.AddFocusChangedEventHandler(nil, Handler));
    if not Added then
      Exit;
    Field := Default(TLoginField);
    while not TThread.CheckTerminated do
    try
      if WaitForSingleObject(News.Wake, IfThen((Field.Kind = lfNone) and (Watch.FPlace.Box.Path = ''), 500, 150)) = WAIT_OBJECT_0 then
      begin
        // only the last of several focus changes is worth asking about
        E := News.Take;
        if E <> nil then
        begin
          Field := Describe(Bus, E);
          Watch.SetCurrent(Field);
          Notes.Enter(Field);
          if Watch.WantsForms then
          begin
            Watch.SetForm(Default(TFormPlace));
            Node := Bus.NodeOf(E);
            if Bus.IsWeb(Node) and not IsAgneta(Bus.ProcessID(Node)) and MayBeFormBox(Bus.ReadBox(E)) then
              Watch.LookForForm(Node, Bus.ProcessID(Node), Bus.Bounds(Node));
          end;
          E := nil;
        end;
      end;
      Notes.Look;
      if Watch.WantsForms and (Watch.FPlace.Box.Path <> '') then
        Watch.MoveForm(Bus.Bounds(Watch.FPlace.Box));
    except
      // a box that went away while it was asked about; the next event will do
      E := nil;
      Field := Default(TLoginField);
      Sleep(100);
    end;
  finally
    if Added then
      Bus.Auto.RemoveFocusChangedEventHandler(Handler);
    Notes.Free;
    Handler := nil;
    TBoxes.Clear;
    ThreadBus := nil;
    Bus.Free;
    CoUninitialize;
  end;
end;
