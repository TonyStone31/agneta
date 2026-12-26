unit WindowPlace;

{$mode ObjFPC}{$H+}

// The size of a window, kept apart from the scaling of the screen, and its
// place on that screen.

interface

uses
  Types, Controls, Forms;

// The place and size of a window on this computer, in a file of its own. The
// size is kept at 96 PPI, so another scaling does not change it.
procedure SavePlace(Form: TForm; const FileName: string; const Section: string = 'Window');
// Call it before the LCL scales the form to the screen.
procedure RestorePlace(Form: TForm; const FileName: string; const Section: string = 'Window');
// The whole window, title bar and the bar at the bottom included, goes on the
// work area of its screen, smaller if it has to be.
procedure FitOnScreen(Form: TForm; FirstStart: boolean);
// Windows writes at the top of an edit box, so one that fills a higher row
// gets the height of its text, in the middle. Also before the scaling.
procedure TrimEdits(Parent: TWinControl);

var
  // Where questions go while the program itself is out of sight, such as the
  // box a login is wanted for. Empty for the middle of the program.
  AskNear: TRect;

// The top left corner of the form goes there, kept on that monitor.
procedure PlaceNear(Form: TForm; const Target: TRect);
// At AskNear, when there is one.
procedure PlaceQuestion(Form: TForm);

implementation

uses
  Classes, SysUtils, IniFiles, Math, StdCtrls, LCLType, LCLIntf;

procedure PlaceNear(Form: TForm; const Target: TRect);
var
  Area: TRect;
begin
  Form.Position := poDesigned;
  Area := Screen.MonitorFromPoint(Target.TopLeft).BoundsRect;
  Form.Left := EnsureRange(Target.Left, Area.Left, Max(Area.Left, Area.Right - Form.Width));
  Form.Top := EnsureRange(Target.Top, Area.Top, Max(Area.Top, Area.Bottom - Form.Height));
end;

procedure PlaceQuestion(Form: TForm);
begin
  if not AskNear.IsEmpty then
    PlaceNear(Form, AskNear);
end;

procedure SavePlace(Form: TForm; const FileName: string; const Section: string = 'Window');
var
  F: TIniFile;
begin
  try
    ForceDirectories(ExtractFilePath(FileName));
    F := TIniFile.Create(FileName);
    try
      F.WriteInteger(Section, 'Left', Form.Left);
      F.WriteInteger(Section, 'Top', Form.Top);
      F.WriteInteger(Section, 'Width96', Form.ScaleFormTo96(Form.Width));
      F.WriteInteger(Section, 'Height96', Form.ScaleFormTo96(Form.Height));
      F.UpdateFile;
    finally
      F.Free;
    end;
  except
    // a place not kept is no reason to stop
  end;
end;

procedure RestorePlace(Form: TForm; const FileName: string; const Section: string = 'Window');
var
  F: TIniFile;
  W, H: integer;
begin
  F := TIniFile.Create(FileName);
  try
    Form.Left := F.ReadInteger(Section, 'Left', Form.Left);
    Form.Top := F.ReadInteger(Section, 'Top', Form.Top);
    W := F.ReadInteger(Section, 'Width96', 0);
    H := F.ReadInteger(Section, 'Height96', 0);
  finally
    F.Free;
  end;
  if (W > 0) and (H > 0) then
  begin
    Form.Width := Form.Scale96ToForm(W);
    Form.Height := Form.Scale96ToForm(H);
  end;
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
