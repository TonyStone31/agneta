unit WindowPlace;

{$mode ObjFPC}{$H+}

// The size of a window, kept apart from the scaling of the screen, and its
// place on that screen.

interface

uses
  Controls, Forms, XMLPropStorage;

// The size is kept at 96 PPI, so another scaling does not change it.
procedure SaveSize(Form: TForm; Storage: TXMLPropStorage);
// Call it before the LCL scales the form to the screen. Settings from before
// that hold the size in pixels of the screen.
procedure RestoreSize(Form: TForm; Storage: TXMLPropStorage);
// The whole window, title bar and the bar at the bottom included, goes on the
// work area of its screen, smaller if it has to be.
procedure FitOnScreen(Form: TForm; FirstStart: boolean);
// Windows writes at the top of an edit box, so one that fills a higher row
// gets the height of its text, in the middle. Also before the scaling.
procedure TrimEdits(Parent: TWinControl);

implementation

uses
  Classes, Types, Math, StdCtrls, LCLType, LCLIntf;

procedure SaveSize(Form: TForm; Storage: TXMLPropStorage);
begin
  Storage.WriteInteger(Form.Name + '_Width96', Form.ScaleFormTo96(Form.Width));
  Storage.WriteInteger(Form.Name + '_Height96', Form.ScaleFormTo96(Form.Height));
end;

procedure RestoreSize(Form: TForm; Storage: TXMLPropStorage);
var
  W, H, ScreenPPI: integer;
begin
  W := Storage.ReadInteger(Form.Name + '_Width96', 0);
  H := Storage.ReadInteger(Form.Name + '_Height96', 0);
  if (W > 0) and (H > 0) then
  begin
    Form.Width := Form.Scale96ToForm(W);
    Form.Height := Form.Scale96ToForm(H);
    Exit;
  end;
  W := Storage.ReadInteger(Form.Name + '_Width', 0);
  H := Storage.ReadInteger(Form.Name + '_Height', 0);
  if (W <= 0) or (H <= 0) then
    Exit;
  // the scaling the LCL gives the form after this, as in TCustomForm.AfterConstruction
  ScreenPPI := Form.PixelsPerInch;
  if Application.Scaled and Form.Scaled then
    if Form.Monitor <> nil then
      ScreenPPI := Form.Monitor.PixelsPerInch
    else
      ScreenPPI := Screen.PixelsPerInch;
  if ScreenPPI <= 0 then
    ScreenPPI := Form.PixelsPerInch;
  Form.Width := MulDiv(W, Form.PixelsPerInch, ScreenPPI);
  Form.Height := MulDiv(H, Form.PixelsPerInch, ScreenPPI);
end;

procedure FitOnScreen(Form: TForm; FirstStart: boolean);
var
  Area, Outer, Inner: TRect;
  FrameW, FrameH, X, Y: integer;
begin
  if Form.Monitor <> nil then
    Area := Form.Monitor.WorkareaRect
  else
    Area := Screen.WorkAreaRect;
  if Area.IsEmpty then
    Exit;
  Form.HandleNeeded;
  FrameW := 0;
  FrameH := 0;
  // from the window itself: the system may have cut it to the screen already
  if (GetWindowRect(Form.Handle, Outer) <> 0) and LCLIntf.GetClientRect(Form.Handle, Inner) then
  begin
    FrameW := Outer.Width - Inner.Width;
    FrameH := Outer.Height - Inner.Height;
  end;
  // GTK 3 knows no frame before the window is up: room for a title bar then
  if not InRange(FrameW, 0, 99) or not InRange(FrameH, 0, 199) then
  begin
    FrameW := 0;
    FrameH := 36;
  end;
  if Form.Width + FrameW > Area.Width then
    Form.Width := Area.Width - FrameW;
  if Form.Height + FrameH > Area.Height then
    Form.Height := Area.Height - FrameH;
  X := Max(Area.Left, Min(Form.Left, Area.Right - Form.Width - FrameW));
  Y := Max(Area.Top, Min(Form.Top, Area.Bottom - Form.Height - FrameH));
  // the first start: a little room above and below, in the middle of the screen
  if FirstStart then
  begin
    if Form.Height + FrameH > Area.Height * 9 div 10 then
      Form.Height := Area.Height * 9 div 10 - FrameH;
    X := Area.Left + (Area.Width - Form.Width - FrameW) div 2;
    Y := Area.Top + (Area.Height - Form.Height - FrameH) div 2;
  end;
  // centering again on a later show would undo this
  Form.Position := poDesigned;
  if (X <> Form.Left) or (Y <> Form.Top) then
    Form.SetBounds(X, Y, Form.Width, Form.Height);
end;

procedure TrimEdits(Parent: TWinControl);
{$IFDEF WINDOWS}
const
  Needed = 24;
var
  I, J, Extra: integer;
  Box: TControl;
begin
  for I := 0 to Parent.ControlCount - 1 do
  begin
    Box := Parent.Controls[I];
    if (Box is TEdit) and (Box.Align = alClient) then
    begin
      Extra := Parent.Height - Needed - 2 * Box.BorderSpacing.Around - Box.BorderSpacing.Top - Box.BorderSpacing.Bottom;
      for J := 0 to Parent.ControlCount - 1 do
        if Parent.Controls[J].Align in [alTop, alBottom] then
          Dec(Extra, Parent.Controls[J].Height);
      if Extra > 0 then
      begin
        Box.BorderSpacing.Top := Box.BorderSpacing.Top + Extra div 2;
        Box.BorderSpacing.Bottom := Box.BorderSpacing.Bottom + Extra - Extra div 2;
      end;
    end
    else if Box is TWinControl then
      TrimEdits(TWinControl(Box));
  end;
end;
{$ELSE}
begin
end;
{$ENDIF}

end.
