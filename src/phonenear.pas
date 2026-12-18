unit PhoneNear;

{$mode ObjFPC}{$H+}

// Decides from what the radio and the phone tell whether the phone went away.

interface

type

  { TLeaveWatch }

  // The times are those of GetTickCount64.
  TLeaveWatch = class
  private
    FSeen: boolean;
    FLostAt, FWalkedAt: QWord;
    FReadings: integer;
    FUsual, FLately: double;
    function Walked(Tick: QWord): boolean;
  public
    // The phone answers.
    procedure Here;
    // The line to it ended, or it was called and did not answer.
    procedure Lost(Tick: QWord);
    // The phone feels that somebody walks with it.
    procedure Walking(Tick: QWord);
    // How strong the radio hears it, in decibels.
    procedure Signal(Level: integer; Tick: QWord);
    // The walk was acted on. It takes another one to count again.
    procedure Told;
    // Why it counts as gone, or ''. One that was never here cannot leave.
    function Gone(Tick: QWord): string;
    property Seen: boolean read FSeen;
  end;

implementation

uses
  SysUtils;

const
  Patience = 30000;       // a line breaks now and then with the phone in the same room
  WalkPatience = 5000;
  WalkCounts = 90000;
  Weaker = 10;
  ReadingsNeeded = 15;    // before it is known what is usual

  { TLeaveWatch }

function TLeaveWatch.Walked(Tick: QWord): boolean;
begin
  Result := (FWalkedAt > 0) and (Tick <= FWalkedAt + WalkCounts);
end;

procedure TLeaveWatch.Here;
begin
  FSeen := True;
  FLostAt := 0;
end;

procedure TLeaveWatch.Lost(Tick: QWord);
begin
  if FSeen and (FLostAt = 0) then
    FLostAt := Tick;
end;

procedure TLeaveWatch.Walking(Tick: QWord);
begin
  FWalkedAt := Tick;
end;

procedure TLeaveWatch.Told;
begin
  FWalkedAt := 0;
end;

procedure TLeaveWatch.Signal(Level: integer; Tick: QWord);
begin
  if FReadings = 0 then
  begin
    FUsual := Level;
    FLately := Level;
  end;
  Inc(FReadings);
  FLately := FLately + (Level - FLately) / 2;
  // what is usual at the desk is not learned on the way out
  if not Walked(Tick) then
    FUsual := FUsual + (Level - FUsual) / 10;
end;

function TLeaveWatch.Gone(Tick: QWord): string;
begin
  Result := '';
  if not FSeen then
    Exit;
  if FLostAt > 0 then
  begin
    if Walked(FLostAt) and (Tick >= FLostAt + WalkPatience) then
      Result := 'somebody walked away with the phone'
    else if Tick >= FLostAt + Patience then
      Result := 'the phone is out of reach';
  end
  else if Walked(Tick) and (FReadings >= ReadingsNeeded) and (FLately <= FUsual - Weaker) then
    Result := Format('somebody walks away with the phone, and its signal fell by %.0f dB', [FUsual - FLately]);
end;

end.
