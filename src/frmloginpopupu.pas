unit frmloginpopupu;

{$mode ObjFPC}{$H+}

// The panel beside a login box, with a frame around the box. It never takes the
// focus, so the box keeps it and a chosen login can be typed straight in.

interface

uses
  Classes, SysUtils, Forms, Controls, Graphics, ExtCtrls, Types, LCLType, LMessages;

type
  // what a row does that is no login
  // pcUnlock and the three after it are the ways to open the vault
  TPopupCommand = (pcNone, pcUnlock, pcUnlockPhone, pcUnlockKey, pcUnlockWords, pcNewPassword, pcUnsaved, pcSaveMade, pcOther, pcAlike,
    pcCode, pcKeepCode, pcUnsavedCode, pcTypeEnter);

  TPopupRow = record
    ID: string;        // of the entry; empty for a command
    Command: TPopupCommand;   // pcAlike for an entry of a site that is only called the same
    Title, Detail: string;
    Login: string;     // the entry a command is for, as pcTypeEnter
  end;

  TPopupRows = array of TPopupRow;

  TPopupChoice = procedure(const Row: TPopupRow) of object;
  TPopupPassword = function(const Row: TPopupRow): string of object;
  TPopupPicture = function(const Row: TPopupRow): TGraphic of object;

  TPopupPart = (ppNone, ppClose, ppRow, ppShow, ppOpen);

  { TfrmLoginPopup }

  TfrmLoginPopup = class(TForm)
    pbRows: TPaintBox;
    tmrHide: TTimer;
    tmrWatch: TTimer;
    procedure pbRowsMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: integer);
    procedure pbRowsMouseLeave(Sender: TObject);
    procedure pbRowsMouseMove(Sender: TObject; Shift: TShiftState; X, Y: integer);
    procedure pbRowsMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: integer);
    procedure pbRowsPaint(Sender: TObject);
    procedure tmrHideTimer(Sender: TObject);
    procedure tmrWatchTimer(Sender: TObject);
    procedure FormHide(Sender: TObject);
  private
    FHeading: string;
    FImages: TImageList;
    FRows: TPopupRows;
    FHot: integer;
    FChosen: TPopupRow;
    FOnChoose: TPopupChoice;
    FOnDismiss: TNotifyEvent;
    FOnOpen: TPopupChoice;
    FOnPassword: TPopupPassword;
    FOpening: boolean;
    FHotPart: TPopupPart;
    FShown: integer;         // the row whose password is readable, or -1
    FField: TRect;
    FPanel: TRect;           // where the list is in this window
    FOnPicture: TPopupPicture;
    FProcessID: longint;
    FOnBrowserList: TNotifyEvent;
    FListsClosed: integer;   // of the browser, one soon after the other
    FListAt: QWord;
    FDragging: boolean;      // held by its head
    FMoved: boolean;         // put elsewhere by hand: it stays there, without the frame
    FDragFrom, FDragStart: TPoint;  // the mouse and the window when the drag began
    function HeadHeight: integer;
    function InHead(X, Y: integer): boolean;
    procedure Detach;
    function RowHeight(Row: integer): integer;
    function RowTop(Row: integer): integer;
    function IconLeft(Part: TPopupPart): integer;
    procedure Shape(const Frame: TRect);
    procedure Hit(X, Y: integer; out Row: integer; out Part: TPopupPart);
    procedure Choose(Data: PtrInt);
  protected
    {$IFDEF WINDOWS}
    procedure CreateParams(var Params: TCreateParams); override;
    procedure SetZOrder(TopMost: boolean); override;
    procedure WMWindowPosChanging(var Message: TLMWindowPosMsg); message LM_WINDOWPOSCHANGING;
    {$ENDIF}
  public
    constructor Create(AOwner: TComponent); override;
    destructor Destroy; override;
    procedure ShowRows(const Heading: string; const Rows: TPopupRows; const Field: TRect; ProcessID: longint);
    // The box went elsewhere on the screen.
    procedure Follow(const Place: TRect);
    property OnChoose: TPopupChoice read FOnChoose write FOnChoose;
    // The button at the end of a row, to see the entry itself.
    property OnOpen: TPopupChoice read FOnOpen write FOnOpen;
    // Where the pictures of the buttons are.
    property Images: TImageList read FImages write FImages;
    // Asked for a password when it is to be shown.
    property OnPassword: TPopupPassword read FOnPassword write FOnPassword;
    // The icon of the site, or nil.
    property OnPicture: TPopupPicture read FOnPicture write FOnPicture;
    // The browser has put a list of its own at the box.
    property OnBrowserList: TNotifyEvent read FOnBrowserList write FOnBrowserList;
    property OnDismiss: TNotifyEvent read FOnDismiss write FOnDismiss;
  end;

implementation

uses
  Math, LCLIntf, InkDraw, ListStyle, BrowserPopup, FormFields;

  {$R *.lfm}

const
  IconStep = 34;
  PanelWidth = 400;
  Corner = 14;
  // between the list and the box
  Gap = 22;
  // of the frame around the box
  FrameWidth = 3;
  FrameGap = 4;
  // where the text of a row begins
  TextLeft = 64;
  // lists of the browser to close until it was quiet for so long
  MostLists = 6;
  QuietMs = 3000;

constructor TfrmLoginPopup.Create(AOwner: TComponent);
begin
  inherited Create(AOwner);
  ControlStyle := ControlStyle + [csNoFocus];
  FHot := -1;
  FShown := -1;
end;

{$IFDEF WINDOWS}
const
  WS_EX_NOACTIVATE = $08000000;

// Windows would make it the active window when it is shown or clicked.
procedure TfrmLoginPopup.CreateParams(var Params: TCreateParams);
begin
  inherited CreateParams(Params);
  Params.ExStyle := Params.ExStyle or WS_EX_NOACTIVATE or WS_EX_TOOLWINDOW;
end;

// Show would ask for the front, and sometimes get it. The browser then loses
// the focus, the list goes away, the browser gets it back, and so on.
procedure TfrmLoginPopup.SetZOrder(TopMost: boolean);
begin
  if TopMost and HandleAllocated then
    SetWindowPos(Handle, HWND_TOPMOST, 0, 0, 0, 0, SWP_NOMOVE or SWP_NOSIZE or SWP_NOACTIVATE);
end;

// Nor may it become the active window by being shown.
procedure TfrmLoginPopup.WMWindowPosChanging(var Message: TLMWindowPosMsg);
begin
  Message.WindowPos^.flags := Message.WindowPos^.flags or SWP_NOACTIVATE;
  inherited;
end;
{$ENDIF}

destructor TfrmLoginPopup.Destroy;
begin
  Application.RemoveAsyncCalls(Self);
  inherited Destroy;
end;

function TfrmLoginPopup.HeadHeight: integer;
begin
  Result := Scale96ToForm(58);
end;

// A login has a line for its name, the user name and the password.
function TfrmLoginPopup.RowHeight(Row: integer): integer;
begin
  if FRows[Row].ID <> '' then
    Result := Scale96ToForm(74)
  else if FRows[Row].Detail <> '' then
    Result := Scale96ToForm(58)
  else
    Result := Scale96ToForm(44);
end;

function TfrmLoginPopup.RowTop(Row: integer): integer;
var
  I: integer;
begin
  Result := FPanel.Top + HeadHeight + Scale96ToForm(6);
  for I := 0 to Row - 1 do
    Inc(Result, RowHeight(I));
end;

function TfrmLoginPopup.IconLeft(Part: TPopupPart): integer;
begin
  Result := FPanel.Right - Scale96ToForm(IconStep + 10);
  if Part = ppShow then
    Dec(Result, Scale96ToForm(IconStep));
end;

procedure TfrmLoginPopup.ShowRows(const Heading: string; const Rows: TPopupRows; const Field: TRect; ProcessID: longint);
begin
  FMoved := False;
  FDragging := False;
  FHeading := Heading;
  FRows := Rows;
  FHot := -1;
  FHotPart := ppNone;
  FShown := -1;
  FProcessID := ProcessID;
  tmrHide.Enabled := False;
  tmrHide.Enabled := True;
  Follow(Field);
  // often, as the other list is about to open or just did
  tmrWatch.Interval := 40;
  tmrWatch.Enabled := ProcessID <> 0;
  tmrWatchTimer(nil);
end;

procedure TfrmLoginPopup.Follow(const Place: TRect);
var
  Field, Area, Panel, Frame, Whole: TRect;
  W, H, G: integer;
begin
  Field := ReportedPlace(Place.Left, Place.Top, double(Place.Right) - Place.Left, double(Place.Bottom) - Place.Top);
  FField := Field;
  // where it was put by hand, it stays
  if FMoved then
    Exit;
  FPanel := Rect(0, 0, 0, 0);
  W := Scale96ToForm(PanelWidth);
  H := RowTop(Length(FRows)) + Scale96ToForm(8);
  G := Scale96ToForm(Gap);
  Area := Screen.MonitorFromPoint(Field.TopLeft).WorkareaRect;
  // the left side is free most often, and below the box is the browser's place
  if Field.Left - G - W >= Area.Left then
    Panel := Bounds(Field.Left - G - W, Field.Top - Scale96ToForm(12), W, H)
  else if Field.Right + G + W <= Area.Right then
    Panel := Bounds(Field.Right + G, Field.Top - Scale96ToForm(12), W, H)
  {$IFDEF WINDOWS}
  // no room beside it, and below it the browser's list stays open
  else if Field.Top - G - H >= Area.Top then
    Panel := Bounds(Field.Left, Field.Top - G - H, W, H)
  {$ENDIF}
  else if Field.Bottom + G + H <= Area.Bottom then
    Panel := Bounds(Field.Left, Field.Bottom + G, W, H)
  else
    Panel := Bounds(Field.Left, Field.Top - G - H, W, H);
  Panel.Offset(EnsureRange(Panel.Left, Area.Left, Max(Area.Left, Area.Right - W)) - Panel.Left,
    EnsureRange(Panel.Top, Area.Top, Max(Area.Top, Area.Bottom - H)) - Panel.Top);
  Frame := Field;
  Frame.Inflate(Scale96ToForm(FrameGap + FrameWidth), Scale96ToForm(FrameGap + FrameWidth));
  // a box that does not tell its place, or one of a whole page, has no frame
  if Field.IsEmpty or (Field.Height > Scale96ToForm(120)) then
    Frame := Panel;
  {$IFDEF LCLCOCOA}
  // a window there keeps its whole rectangle, which would cover the box
  Frame := Panel;
  {$ENDIF}
  Whole := TRect.Union(Panel, Frame);
  FPanel := Panel;
  FPanel.Offset(-Whole.Left, -Whole.Top);
  Frame.Offset(-Whole.Left, -Whole.Top);
  SetBounds(Whole.Left, Whole.Top, Whole.Width, Whole.Height);
  Shape(Frame);
  {$IFDEF LCLCOCOA}
  // Show would bring Agneta in front, and what is typed would go there
  Visible := True;
  {$ELSE}
  Show;
  {$ENDIF}
  Shape(Frame);
  pbRows.Invalidate;
end;

// Only the list, the frame and a pointer between them are there; clicks go
// through the rest.
procedure TfrmLoginPopup.Shape(const Frame: TRect);
var
  All, Part: HRGN;
  Tip: array[0..2] of TPoint;
  Half, Middle, Line: integer;

  procedure Join(Mode: longint);
  begin
    CombineRgn(All, All, Part, Mode);
    DeleteObject(Part);
  end;

begin
  HandleNeeded;
  Half := Scale96ToForm(Corner);
  All := CreateRoundRectRgn(FPanel.Left, FPanel.Top, FPanel.Right + 1, FPanel.Bottom + 1, Half, Half);
  if Frame <> FPanel then
  begin
    Line := Scale96ToForm(FrameWidth);
    Part := CreateRectRgn(Frame.Left, Frame.Top, Frame.Right, Frame.Bottom);
    Join(RGN_OR);
    Part := CreateRectRgn(Frame.Left + Line, Frame.Top + Line, Frame.Right - Line, Frame.Bottom - Line);
    if not FPanel.IntersectsWith(Frame) then
      Join(RGN_DIFF)
    else
      DeleteObject(Part);
    Half := Scale96ToForm(11);
    Middle := EnsureRange((Frame.Top + Frame.Bottom) div 2, FPanel.Top + 2 * Half, Max(FPanel.Top + 2 * Half, FPanel.Bottom - 2 * Half));
    if FPanel.Right <= Frame.Left then
    begin
      Tip[0] := Point(FPanel.Right - 1, Middle - Half);
      Tip[1] := Point(FPanel.Right - 1, Middle + Half);
      Tip[2] := Point(Frame.Left + 1, (Frame.Top + Frame.Bottom) div 2);
    end
    else if FPanel.Left >= Frame.Right then
    begin
      Tip[0] := Point(FPanel.Left + 1, Middle - Half);
      Tip[1] := Point(FPanel.Left + 1, Middle + Half);
      Tip[2] := Point(Frame.Right - 1, (Frame.Top + Frame.Bottom) div 2);
    end
    else
    begin
      Middle := FPanel.Left + 3 * Half;
      Tip[0] := Point(Middle - Half, FPanel.Top + 1);
      Tip[1] := Point(Middle + Half, FPanel.Top + 1);
      Tip[2] := Point(Middle, Frame.Bottom - 1);
      if FPanel.Top < Frame.Top then
      begin
        Tip[0].Y := FPanel.Bottom - 1;
        Tip[1].Y := FPanel.Bottom - 1;
        Tip[2].Y := Frame.Top + 1;
      end;
    end;
    Part := CreatePolygonRgn(@Tip[0], 3, ALTERNATE);
    Join(RGN_OR);
  end;
  // takes the region over
  SetWindowRgn(Handle, All, True);
end;

procedure TfrmLoginPopup.FormHide(Sender: TObject);
begin
  tmrWatch.Enabled := False;
  FShown := -1;
end;

// Two lists on top of each other are one too many.
procedure TfrmLoginPopup.tmrWatchTimer(Sender: TObject);
begin
  if tmrWatch.Enabled and Visible and Assigned(FOnBrowserList) and BrowserListOpen(FField, FProcessID) then
  begin
    if GetTickCount64 - FListAt > QuietMs then
      FListsClosed := 0;
    FListAt := GetTickCount64;
    // one that always comes back is left alone
    if FListsClosed < MostLists then
    begin
      Inc(FListsClosed);
      FOnBrowserList(Self);
    end;
  end;
  // it only comes back when something is typed
  if (Sender <> nil) and (tmrWatch.Interval < 250) then
    tmrWatch.Interval := tmrWatch.Interval + 5;
end;

procedure TfrmLoginPopup.Hit(X, Y: integer; out Row: integer; out Part: TPopupPart);
begin
  Part := ppNone;
  Row := -1;
  if not PtInRect(FPanel, Point(X, Y)) then
    Exit;
  if Y < FPanel.Top + HeadHeight then
  begin
    if X >= FPanel.Right - Scale96ToForm(44) then
      Part := ppClose;
    Exit;
  end;
  if Y < RowTop(0) then
    Exit;
  Row := 0;
  while (Row < Length(FRows)) and (Y >= RowTop(Row) + RowHeight(Row)) do
    Inc(Row);
  if Row = Length(FRows) then
  begin
    Row := -1;
    Exit;
  end;
  Part := ppRow;
  if FRows[Row].ID <> '' then
    if X >= IconLeft(ppOpen) then
      Part := ppOpen
    // a code has nothing to uncover
    else if (X >= IconLeft(ppShow)) and not (FRows[Row].Command in [pcCode, pcKeepCode]) then
      Part := ppShow;
end;

// The head but its close cross, where the window is held to move it.
function TfrmLoginPopup.InHead(X, Y: integer): boolean;
begin
  Result := PtInRect(FPanel, Point(X, Y)) and (Y < FPanel.Top + HeadHeight) and (X < FPanel.Right - Scale96ToForm(44));
end;

// Only the list is left, without the frame and the pointer to the box.
procedure TfrmLoginPopup.Detach;
var
  Panel: TRect;
begin
  if FMoved then
    Exit;
  FMoved := True;
  Panel := FPanel;
  Panel.Offset(Left, Top);
  FPanel := Rect(0, 0, Panel.Width, Panel.Height);
  SetBounds(Panel.Left, Panel.Top, Panel.Width, Panel.Height);
  Shape(FPanel);
  pbRows.Invalidate;
end;

procedure TfrmLoginPopup.pbRowsMouseDown(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: integer);
begin
  if (Button <> mbLeft) or not InHead(X, Y) then
    Exit;
  Detach;
  FDragging := True;
  FDragFrom := Mouse.CursorPos;
  FDragStart := Point(Left, Top);
end;

procedure TfrmLoginPopup.pbRowsMouseMove(Sender: TObject; Shift: TShiftState; X, Y: integer);
var
  Row: integer;
  Part: TPopupPart;
  Now: TPoint;
begin
  if FDragging then
  begin
    Now := Mouse.CursorPos;
    SetBounds(FDragStart.X + Now.X - FDragFrom.X, FDragStart.Y + Now.Y - FDragFrom.Y, Width, Height);
    // not gone while it is being moved
    tmrHide.Enabled := False;
    tmrHide.Enabled := True;
    Exit;
  end;
  Hit(X, Y, Row, Part);
  if (Row = FHot) and (Part = FHotPart) then
    Exit;
  FHot := Row;
  FHotPart := Part;
  if (Part = ppNone) and InHead(X, Y) then
    pbRows.Cursor := crSizeAll
  else if Part = ppNone then
    pbRows.Cursor := crDefault
  else
    pbRows.Cursor := crHandPoint;
  pbRows.Invalidate;
end;

procedure TfrmLoginPopup.pbRowsMouseLeave(Sender: TObject);
begin
  FHot := -1;
  FHotPart := ppNone;
  pbRows.Invalidate;
end;

procedure TfrmLoginPopup.pbRowsMouseUp(Sender: TObject; Button: TMouseButton; Shift: TShiftState; X, Y: integer);
var
  Row: integer;
  Part: TPopupPart;
begin
  if Button <> mbLeft then
    Exit;
  if FDragging then
  begin
    FDragging := False;
    Exit;
  end;
  Hit(X, Y, Row, Part);
  case Part of
    ppClose:
    begin
      Hide;
      if Assigned(FOnDismiss) then
        FOnDismiss(Self);
    end;
    ppShow:
    begin
      if FShown = Row then
        FShown := -1
      else
        FShown := Row;
      // time to read it
      tmrHide.Enabled := False;
      tmrHide.Enabled := True;
      pbRows.Invalidate;
    end;
    ppRow, ppOpen:
    begin
      FChosen := FRows[Row];
      FOpening := Part = ppOpen;
      Hide;
      // after the click is over, so the typing does not mix with it
      Application.QueueAsyncCall(@Choose, 0);
    end;
  end;
end;

procedure TfrmLoginPopup.Choose(Data: PtrInt);
begin
  if FOpening then
  begin
    if Assigned(FOnOpen) then
      FOnOpen(FChosen);
  end
  else if Assigned(FOnChoose) then
    FOnChoose(FChosen);
end;

procedure TfrmLoginPopup.tmrHideTimer(Sender: TObject);
begin
  tmrHide.Enabled := False;
  Hide;
end;

procedure TfrmLoginPopup.pbRowsPaint(Sender: TObject);
var
  C: TCanvas;
  I, Line, X, Y, Right, Round: integer;
  R: TRect;
  Row: TPopupRow;
  Picture: TGraphic;
  Secret: string;

  procedure Put(const Text: string; AColor: TColor; Bold: boolean; AtX, AtY, ARight: integer);
  begin
    C.Brush.Style := bsClear;
    C.Font.Color := AColor;
    if Bold then
      C.Font.Style := [fsBold]
    else
      C.Font.Style := [];
    C.TextRect(Rect(AtX, AtY, ARight, AtY + Line + 2), AtX, AtY, Text);
  end;

  procedure Plate(const Box: TRect; AColor: TColor);
  begin
    C.Brush.Style := bsSolid;
    C.Brush.Color := AColor;
    C.Pen.Color := AColor;
    C.RoundRect(Box, Round, Round);
  end;

  procedure Icon(const Box: TRect; Image, Size: integer);
  begin
    if FImages <> nil then
      FImages.DrawForControl(C, Box.Left + (Box.Width - Scale96ToForm(Size)) div 2, Box.Top + (Box.Height - Scale96ToForm(Size)) div 2, Image, Size, Self);
  end;

  procedure Button(Part: TPopupPart; Image: integer);
  var
    Box: TRect;
  begin
    Box := Bounds(IconLeft(Part), R.Top + (R.Height - Scale96ToForm(IconStep)) div 2, Scale96ToForm(IconStep), Scale96ToForm(IconStep));
    if (I = FHot) and (FHotPart = Part) then
      Plate(Box, MixColor(clWindow, clWindowText, 0.2));
    Icon(Box, Image, 20);
  end;

  function ImageOf(Command: TPopupCommand): integer;
  begin
    case Command of
      pcUnlock, pcUnlockKey: Result := icLock;
      pcUnlockPhone: Result := icPhone;
      pcUnlockWords: Result := icHelp;
      pcNewPassword: Result := icGenerate;
      pcUnsaved: Result := icLogin;
      pcKeepCode: Result := icScan;
      pcUnsavedCode: Result := icCodes;
      pcSaveMade: Result := icSave;
      pcTypeEnter: Result := icLogin;
      else
        Result := icMenu;
    end;
  end;

begin
  C := pbRows.Canvas;
  C.AntialiasingMode := amOn;
  Round := Scale96ToForm(10);
  // the frame and the pointer show nothing but this
  C.Brush.Style := bsSolid;
  C.Brush.Color := Accent;
  C.FillRect(ClientRect);
  R := FPanel;
  R.Top := R.Top + HeadHeight;
  R.Inflate(-2, 0, -2, -2);
  Plate(R, ColorToRGB(clWindow));
  // square where it meets the band on top
  C.FillRect(Rect(R.Left, R.Top, R.Right, R.Top + Round));

  // whose list this is, as the browser may show one of its own
  C.Font.Assign(Font);
  Line := C.TextHeight('Hg');
  DrawHead(C, Bounds(FPanel.Left, FPanel.Top, FPanel.Width - Scale96ToForm(44), HeadHeight), Application.Title, FHeading);
  Y := FPanel.Top + HeadHeight div 2;
  // the close cross
  I := Scale96ToForm(5);
  X := FPanel.Right - Scale96ToForm(22);
  C.Pen.Color := MixColor(Accent, clWhite, 0.75);
  if FHotPart = ppClose then
    C.Pen.Color := clWhite;
  C.Pen.Width := Scale96ToForm(2);
  C.Line(X - I, Y - I, X + I, Y + I);
  C.Line(X - I, Y + I, X + I, Y - I);
  C.Pen.Width := 1;

  for I := 0 to High(FRows) do
  begin
    Row := FRows[I];
    R := Bounds(FPanel.Left + Scale96ToForm(8), RowTop(I), FPanel.Width - Scale96ToForm(16), RowHeight(I));
    if (I = FHot) and (FHotPart <> ppNone) then
      Plate(R, MixColor(clWindow, Accent, 0.22))
    // what one most likely came for
    else if I = 0 then
      Plate(R, MixColor(clWindow, Accent, 0.1));
    Right := R.Right - Scale96ToForm(6);
    X := FPanel.Left + Scale96ToForm(TextLeft);
    Y := Scale96ToForm(36);
    R := Bounds(FPanel.Left + Scale96ToForm(16), R.Top + (R.Height - Y) div 2, Y, Y);
    if Row.ID = '' then
    begin
      Icon(R, ImageOf(Row.Command), 20);
      R := Bounds(R.Left, RowTop(I), R.Width, RowHeight(I));
      if Row.Detail = '' then
        Put(Row.Title, clWindowText, False, X, (R.Top + R.Bottom - Line) div 2, Right)
      else
      begin
        Put(Row.Title, clWindowText, True, X, (R.Top + R.Bottom) div 2 - Line, Right);
        Put(Row.Detail, clGrayText, False, X, (R.Top + R.Bottom) div 2, Right);
      end;
      Continue;
    end;
    Picture := nil;
    if Assigned(FOnPicture) then
      Picture := FOnPicture(Row);
    if Picture <> nil then
    begin
      Plate(R, ColorToRGB(PlateColor));
      R.Inflate(-R.Width div 10, -R.Height div 10);
      C.StretchDraw(R, Picture);
    end
    else
    begin
      Plate(R, Accent);
      Secret := UpperCase(Copy(Row.Title, 1, 1));
      C.Font.Style := [fsBold];
      Put(Secret, clWhite, True, R.Left + (R.Width - C.TextWidth(Secret)) div 2, R.Top + (R.Height - Line) div 2, R.Right);
    end;
    R := Bounds(R.Left, RowTop(I), R.Width, RowHeight(I));
    Right := IconLeft(ppShow);
    Y := R.Top + (R.Height - 3 * Line) div 2;
    Put(Row.Title, clWindowText, True, X, Y, Right);
    Put(Row.Detail, clWindowText, False, X, Y + Line, Right);
    Secret := '';
    if Row.Command = pcKeepCode then
      Secret := 'Keep the one-time code of this page'
    else if Assigned(FOnPassword) then
      Secret := FOnPassword(Row);
    if (I = FHot) and (FHotPart = ppOpen) then
      Put('Open it in Agneta', clGrayText, False, X, Y + 2 * Line, Right)
    else if Secret = '' then
      Put('(no password)', clGrayText, False, X, Y + 2 * Line, Right)
    else if (I = FShown) or (Row.Command in [pcCode, pcKeepCode]) then
      Put(Secret, clWindowText, False, X, Y + 2 * Line, Right)
    else
      // always as many, the length is nobody's business
      Put('••••••••••', clGrayText, False, X, Y + 2 * Line, Right);
    if I = FShown then
      Button(ppShow, icHide)
    else if not (Row.Command in [pcCode, pcKeepCode]) then
      Button(ppShow, icReveal);
    Button(ppOpen, icLogin);
  end;
end;

end.
