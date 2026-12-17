unit ScrollPlace;

{$mode ObjFPC}{$H+}

// A scroll box whose controls stay where they belong. With GTK 3 the LCL adds
// the scrolled distance to a control it moves in a scrolled box, so the
// buttons and the labels come apart when the window gets another size. The
// unit has to come after Forms in the uses clause of a form with a TScrollBox.

interface

uses
  Classes, Controls, Forms;

type

  { TScrollBox }

  TScrollBox = class(Forms.TScrollBox)
  private
    FPlaced: array of TRect;
    procedure PutInPlace(Data: PtrInt);
  protected
    procedure AlignControls(AControl: TControl; var RemainingClientRect: TRect); override;
  public
    destructor Destroy; override;
  end;

// One below the other in this order. A control with alTop that was hidden comes
// back wherever it last was, which may be between others by now.
procedure PutInOrder(const Parts: array of TControl);

implementation

uses
  Types, WSControls;

procedure PutInOrder(const Parts: array of TControl);
var
  I: integer;
begin
  if Length(Parts) = 0 then
    Exit;
  Parts[0].Parent.DisableAlign;
  try
    for I := 0 to High(Parts) do
      Parts[I].Top := I * 1000;
  finally
    Parts[0].Parent.EnableAlign;
  end;
end;

destructor TScrollBox.Destroy;
begin
  Application.RemoveAsyncCalls(Self);
  inherited Destroy;
end;

procedure TScrollBox.AlignControls(AControl: TControl; var RemainingClientRect: TRect);
var
  I: integer;
  Moved: boolean;
begin
  inherited AlignControls(AControl, RemainingClientRect);
  Moved := Length(FPlaced) <> ControlCount;
  SetLength(FPlaced, ControlCount);
  for I := 0 to ControlCount - 1 do
    if FPlaced[I] <> Controls[I].BoundsRect then
    begin
      FPlaced[I] := Controls[I].BoundsRect;
      Moved := True;
    end;
  // the controls get their places after this
  if Moved and (VertScrollBar.Position > 0) and not (csDestroying in ComponentState) then
    Application.QueueAsyncCall(@PutInPlace, 0);
end;

// At the top there is no distance to add.
procedure TScrollBox.PutInPlace(Data: PtrInt);
var
  Place, I: integer;
  C: TControl;
begin
  Place := VertScrollBar.Position;
  if (Place = 0) or not HandleAllocated then
    Exit;
  VertScrollBar.Position := 0;
  for I := 0 to ControlCount - 1 do
  begin
    C := Controls[I];
    if (C is TWinControl) and TWinControl(C).HandleAllocated then
      TWSWinControlClass(C.WidgetSetClass).SetBounds(TWinControl(C), C.Left, C.Top, C.Width, C.Height);
  end;
  VertScrollBar.Position := Place;
  Invalidate;
end;

end.
