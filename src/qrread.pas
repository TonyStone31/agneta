unit qrread;

{$mode ObjFPC}{$H+}

// Finds QR codes in a picture and reads them (ISO 18004). Made for pictures
// of the screen: codes may be turned, covered by a logo or light on dark, but
// not bent or seen at an angle.

interface

uses
  SysUtils;

// Gray has one byte for each point, row by row. Empty when there is no code.
function ReadQRCodes(const Gray: TBytes; Width, Height: integer): TStringArray;

implementation

uses
  Math;

const
  // Check bytes in each block, by level (L, M, Q, H) and version.
  CheckBytes: array[0..3, 1..40] of byte = (
    (7, 10, 15, 20, 26, 18, 20, 24, 30, 18, 20, 24, 26, 30, 22, 24, 28, 30, 28, 28, 28, 28, 30, 30, 26, 28, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30),
    (10, 16, 26, 18, 24, 16, 18, 22, 22, 26, 30, 22, 22, 24, 24, 28, 28, 26, 26, 26, 26, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28, 28),
    (13, 22, 18, 26, 18, 24, 18, 22, 20, 24, 28, 26, 24, 20, 30, 24, 28, 28, 26, 30, 28, 30, 30, 30, 30, 28, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30),
    (17, 28, 22, 16, 22, 28, 26, 26, 24, 28, 24, 28, 22, 24, 24, 30, 28, 28, 26, 28, 30, 24, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30, 30));
  // Blocks, likewise.
  Blocks: array[0..3, 1..40] of byte = (
    (1, 1, 1, 1, 1, 2, 2, 2, 2, 4, 4, 4, 4, 4, 6, 6, 6, 6, 7, 8, 8, 9, 9, 10, 12, 12, 12, 13, 14, 15, 16, 17, 18, 19, 19, 20, 21, 22, 24, 25),
    (1, 1, 1, 2, 2, 4, 4, 4, 5, 5, 5, 8, 9, 9, 10, 10, 11, 13, 14, 16, 17, 17, 18, 20, 21, 23, 25, 26, 28, 29, 31, 33, 35, 37, 38, 40, 43, 45, 47, 49),
    (1, 1, 2, 2, 4, 4, 6, 6, 8, 8, 8, 10, 12, 16, 12, 17, 16, 18, 21, 20, 23, 23, 25, 27, 29, 34, 34, 35, 38, 40, 43, 45, 48, 51, 53, 56, 59, 62, 65, 68),
    (1, 1, 2, 4, 4, 4, 5, 6, 8, 8, 11, 11, 16, 16, 18, 16, 19, 21, 25, 25, 25, 34, 30, 32, 35, 37, 40, 42, 45, 48, 51, 54, 57, 60, 63, 66, 70, 74, 77, 81));

type
  // One of the three big squares of a code.
  TCorner = record
    X, Y, Module: double;
    Seen: integer;
  end;

  { TReader }

  TReader = class
  private
    FGray: TBytes;
    FWidth, FHeight: integer;
    FLimit: integer;
    FInverse: boolean;
    FCorners: array of TCorner;
    FSize, FVersion: integer;
    FCells: array of boolean;   // the modules of the code, row by row
    function Dark(X, Y: integer): boolean; inline;
    function Cell(X, Y: integer): boolean; inline;
    function CrossAt(X, Y, DX, DY: integer; Module: double; out Center, AModule: double): boolean;
    procedure FindCorners;
    function Sample(const A, B, C: TCorner; Version: integer): boolean;
    function Format(out Level, Mask: integer): boolean;
    function Fixed(X, Y: integer): boolean;
    function Codewords(Level, Mask: integer; out Data: TBytes): boolean;
  public
    function Read(Limit: integer; Inverse: boolean): TStringArray;
  end;

var
  Exp2: array[0..509] of byte;
  Log2: array[0..255] of byte;

procedure FillTables;
var
  I, V: integer;
begin
  V := 1;
  for I := 0 to 254 do
  begin
    Exp2[I] := V;
    Exp2[I + 255] := V;
    Log2[V] := I;
    V := V shl 1;
    if V > 255 then
      V := V xor $11D;
  end;
end;

function Times(A, B: byte): byte; inline;
begin
  if (A = 0) or (B = 0) then
    Result := 0
  else
    Result := Exp2[Log2[A] + Log2[B]];
end;

// The value of a polynomial, the constant first, at 2 to the power of P.
function ValueAt(const Poly: TBytes; P: integer): byte;
var
  I: integer;
begin
  Result := 0;
  for I := High(Poly) downto 0 do
    Result := Times(Result, Exp2[P mod 255]) xor Poly[I];
end;

// Puts right what was covered or misread in one block (Reed and Solomon, with
// the ways of Berlekamp and Massey, Chien and Forney).
function Repair(var Block: TBytes; Checks: integer): boolean;
var
  Syndromes, Locator, Before, Next, Omega: TBytes;
  I, J, N, L, Gap, Place, Found: integer;
  D, Last, Factor, Under: byte;

  function Syndrome(P: integer): byte;
  var
    K: integer;
  begin
    Result := 0;
    for K := 0 to High(Block) do
      Result := Times(Result, Exp2[P]) xor Block[K];
  end;

begin
  Result := True;
  Syndromes := nil;
  SetLength(Syndromes, Checks);
  for I := 0 to Checks - 1 do
  begin
    Syndromes[I] := Syndrome(I);
    Result := Result and (Syndromes[I] = 0);
  end;
  if Result then
    Exit;
  Locator := nil;
  SetLength(Locator, Checks + 1);
  Locator[0] := 1;
  Before := Copy(Locator);
  L := 0;
  Gap := 1;
  Last := 1;
  for N := 0 to Checks - 1 do
  begin
    D := Syndromes[N];
    for I := 1 to L do
      D := D xor Times(Locator[I], Syndromes[N - I]);
    if D = 0 then
    begin
      Inc(Gap);
      Continue;
    end;
    Next := Copy(Locator);
    Factor := Times(D, Exp2[255 - Log2[Last]]);
    for I := Gap to Checks do
      Next[I] := Next[I] xor Times(Factor, Before[I - Gap]);
    if 2 * L <= N then
    begin
      Before := Copy(Locator);
      L := N + 1 - L;
      Last := D;
      Gap := 1;
    end
    else
      Inc(Gap);
    Locator := Next;
  end;
  if L > Checks div 2 then
    Exit;
  Omega := nil;
  SetLength(Omega, Checks);
  for I := 0 to Checks - 1 do
    for J := 0 to Min(I, L) do
      Omega[I] := Omega[I] xor Times(Locator[J], Syndromes[I - J]);
  Found := 0;
  for I := 0 to High(Block) do
  begin
    Place := High(Block) - I;
    if ValueAt(Locator, 255 - Place) <> 0 then
      Continue;
    Inc(Found);
    Under := 0;
    for J := 1 to L do
      if Odd(J) then
        Under := Under xor Times(Locator[J], Exp2[((255 - Place) * (J - 1)) mod 255]);
    if Under = 0 then
      Exit;
    D := ValueAt(Omega, 255 - Place);
    if D <> 0 then
      Block[I] := Block[I] xor Times(Exp2[Place], Times(D, Exp2[255 - Log2[Under]]));
  end;
  Result := Found = L;
  for I := 0 to Checks - 1 do
    Result := Result and (Syndrome(I) = 0);
end;

// The text in the bytes of a code.
function TextOf(const Data: TBytes; Version: integer): string;
const
  Letters = '0123456789ABCDEFGHIJKLMNOPQRSTUVWXYZ $%*+-./:';
var
  At, Mode, N, V, Kind: integer;

  function Bits(Count: integer): integer;
  var
    I: integer;
  begin
    Result := 0;
    for I := 1 to Count do
    begin
      Result := Result shl 1;
      if At < Length(Data) * 8 then
        Result := Result or (Data[At shr 3] shr (7 - At and 7)) and 1;
      Inc(At);
    end;
  end;

begin
  Result := '';
  At := 0;
  Kind := Ord(Version > 9) + Ord(Version > 26);
  while At + 4 <= Length(Data) * 8 do
  begin
    Mode := Bits(4);
    case Mode of
      0: Exit;
      1:
      begin
        N := Bits(10 + 2 * Kind);
        while (N > 0) and (At < Length(Data) * 8) do
        begin
          V := Min(N, 3);
          Result := Result + SysUtils.Format('%.*d', [V, Bits(1 + 3 * V)]);
          Dec(N, V);
        end;
      end;
      2:
      begin
        N := Bits(9 + 2 * Kind);
        while (N > 1) and (At < Length(Data) * 8) do
        begin
          V := Bits(11);
          if V >= 45 * 45 then
            Exit('');
          Result := Result + Letters[V div 45 + 1] + Letters[V mod 45 + 1];
          Dec(N, 2);
        end;
        if N = 1 then
          Result := Result + Letters[Min(Bits(6), 44) + 1];
      end;
      4:
      begin
        N := Bits(8 + 8 * Ord(Kind > 0));
        while (N > 0) and (At < Length(Data) * 8) do
        begin
          Result := Result + Chr(Bits(8));
          Dec(N);
        end;
      end;
      // which alphabet; it is always UTF-8 where this is used
      7:
        if Bits(1) = 1 then
          if Bits(1) = 1 then
            Bits(22)
          else
            Bits(14)
        else
          Bits(7);
      else
        Exit('');
    end;
  end;
end;

{ TReader }

function TReader.Dark(X, Y: integer): boolean;
begin
  Result := (X >= 0) and (Y >= 0) and (X < FWidth) and (Y < FHeight) and ((FGray[Y * FWidth + X] < FLimit) <> FInverse);
end;

function TReader.Cell(X, Y: integer): boolean;
begin
  Result := FCells[Y * FSize + X];
end;

// Whether the runs 1, 1, 3, 1, 1 cross at a point, along one direction.
function TReader.CrossAt(X, Y, DX, DY: integer; Module: double; out Center, AModule: double): boolean;
const
  Sides: array[0..1] of integer = (-1, 1);
var
  Runs: array[-2..2] of integer;
  Side, Part, Far, Step: integer;
  Way: array[-1..1] of integer;
  Total: integer;
begin
  Result := False;
  if not Dark(X, Y) then
    Exit;
  FillChar(Runs, SizeOf(Runs), 0);
  Far := Ceil(Module * 6);
  Runs[0] := 1;
  for Side in Sides do
  begin
    Step := 1;
    for Part := 0 to 2 do
    begin
      while (Step <= Far) and (Dark(X + Side * Step * DX, Y + Side * Step * DY) = not Odd(Part)) do
      begin
        Inc(Runs[Part * Side]);
        Inc(Step);
        // outside the picture is light without an end
        if Odd(Part) and (Runs[Part * Side] > Module * 2 + 1) then
          Exit;
      end;
      if Step > Far then
        Exit;
    end;
    Way[Side] := Step - 1;
  end;
  Total := Runs[-2] + Runs[-1] + Runs[0] + Runs[1] + Runs[2];
  AModule := Total / 7;
  for Part := -2 to 2 do
    if Abs(Runs[Part] - AModule * (1 + 2 * Ord(Part = 0))) > AModule * (0.5 + Ord(Part = 0)) + 0.6 then
      Exit;
  Center := (Way[1] - Way[-1]) / 2;
  Result := True;
end;

procedure TReader.FindCorners;
var
  Runs: array[0..4] of integer;
  X, Y, I, Total, MidX, MidY: integer;
  Module, Off, Tall, Wide: double;
  Now, Fits: boolean;

  procedure Add(AX, AY, AModule: double);
  var
    K: integer;
  begin
    for K := 0 to High(FCorners) do
      if (Abs(FCorners[K].X - AX) < AModule * 2) and (Abs(FCorners[K].Y - AY) < AModule * 2) then
      begin
        Inc(FCorners[K].Seen);
        Exit;
      end;
    SetLength(FCorners, Length(FCorners) + 1);
    FCorners[High(FCorners)].X := AX;
    FCorners[High(FCorners)].Y := AY;
    FCorners[High(FCorners)].Module := AModule;
    FCorners[High(FCorners)].Seen := 1;
  end;

begin
  FCorners := nil;
  for Y := 0 to FHeight - 1 do
  begin
    FillChar(Runs, SizeOf(Runs), 0);
    Now := False;
    for X := 0 to FWidth do
    begin
      if Dark(X, Y) = Now then
      begin
        Inc(Runs[4]);
        Continue;
      end;
      // a dark run ends here
      if Now and (Runs[0] > 0) then
      begin
        Total := Runs[0] + Runs[1] + Runs[2] + Runs[3] + Runs[4];
        Module := Total / 7;
        Fits := Total >= 10;
        for I := 0 to 4 do
          Fits := Fits and (Abs(Runs[I] - Module * (1 + 2 * Ord(I = 2))) <= Module * (0.5 + Ord(I = 2)) + 0.6);
        MidX := X - Runs[4] - Runs[3] - (Runs[2] + 1) div 2;
        if Fits and CrossAt(MidX, Y, 0, 1, Module, Off, Tall) and (Abs(Tall - Module) < Module * 0.4 + 0.3) then
        begin
          MidY := Y + Round(Off);
          if CrossAt(MidX, MidY, 1, 0, Module, Off, Wide) then
            Add(MidX + Off, MidY, (Tall + Wide) / 2);
        end;
      end;
      for I := 0 to 3 do
        Runs[I] := Runs[I + 1];
      Runs[4] := 1;
      Now := not Now;
    end;
  end;
end;

// Reads the modules when A, B and C are top left, top right and bottom left.
function TReader.Sample(const A, B, C: TCorner; Version: integer): boolean;
var
  X, Y, Wrong: integer;
  S, T: double;
begin
  FVersion := Version;
  FSize := 17 + 4 * Version;
  SetLength(FCells, FSize * FSize);
  for Y := 0 to FSize - 1 do
    for X := 0 to FSize - 1 do
    begin
      S := (X - 3) / (FSize - 7);
      T := (Y - 3) / (FSize - 7);
      FCells[Y * FSize + X] := Dark(Round(A.X + S * (B.X - A.X) + T * (C.X - A.X)), Round(A.Y + S * (B.Y - A.Y) + T * (C.Y - A.Y)));
    end;
  // the dotted lines between the corners tell whether the size is right
  Wrong := 0;
  for X := 8 to FSize - 9 do
    Inc(Wrong, Ord(Cell(X, 6) = Odd(X)) + Ord(Cell(6, X) = Odd(X)));
  Result := Wrong * 5 <= 2 * (FSize - 16);
end;

// Level of protection and mask, from either of the two places.
function TReader.Format(out Level, Mask: integer): boolean;
const
  Levels: array[0..3] of byte = (1, 0, 3, 2);
var
  Got: array[0..1] of integer;
  I, Value, Code, Place, Off, Best: integer;
begin
  Got[0] := 0;
  Got[1] := 0;
  for I := 0 to 14 do
  begin
    if I < 6 then
      Got[0] := Got[0] or Ord(Cell(8, I)) shl I
    else if I < 8 then
      Got[0] := Got[0] or Ord(Cell(8, I + 1)) shl I
    else if I = 8 then
      Got[0] := Got[0] or Ord(Cell(7, 8)) shl I
    else
      Got[0] := Got[0] or Ord(Cell(14 - I, 8)) shl I;
    if I < 8 then
      Got[1] := Got[1] or Ord(Cell(FSize - 1 - I, 8)) shl I
    else
      Got[1] := Got[1] or Ord(Cell(8, FSize - 15 + I)) shl I;
  end;
  Best := 4;
  for Value := 0 to 31 do
  begin
    Code := Value;
    for I := 1 to 10 do
      Code := (Code shl 1) xor ((Code shr 9) * $537);
    Code := (Value shl 10 or Code and $3FF) xor $5412;
    for Place := 0 to 1 do
    begin
      Off := PopCnt(dword(Code xor Got[Place]));
      if Off < Best then
      begin
        Best := Off;
        Level := Levels[Value shr 3];
        Mask := Value and 7;
      end;
    end;
  end;
  Result := Best < 4;
end;

// The modules that are the same in every code of this size.
function TReader.Fixed(X, Y: integer): boolean;
var
  Count, Step: integer;

// The middle of the small square that V is in, or -1.
  function Near(V: integer): integer;
  var
    I: integer;
  begin
    if Abs(V - 6) <= 2 then
      Exit(0);
    for I := 1 to Count - 1 do
      if Abs(V - (FSize - 7 - (Count - 1 - I) * Step)) <= 2 then
        Exit(I);
    Result := -1;
  end;

var
  I, J: integer;
begin
  if (X = 6) or (Y = 6) or ((X < 9) and (Y < 9)) or ((X >= FSize - 8) and (Y < 9)) or ((X < 9) and (Y >= FSize - 8)) then
    Exit(True);
  if (FVersion >= 7) and (((X >= FSize - 11) and (Y < 6)) or ((Y >= FSize - 11) and (X < 6))) then
    Exit(True);
  if FVersion = 1 then
    Exit(False);
  Count := FVersion div 7 + 2;
  if FVersion = 32 then
    Step := 26
  else
    Step := (FVersion * 4 + Count * 2 + 1) div (Count * 2 - 2) * 2;
  I := Near(X);
  J := Near(Y);
  Result := (I >= 0) and (J >= 0) and not ((I = 0) and (J = 0)) and not ((I = 0) and (J = Count - 1)) and not ((I = Count - 1) and (J = 0));
end;

function TReader.Codewords(Level, Mask: integer; out Data: TBytes): boolean;
var
  Raw: TBytes;
  Parts: array of TBytes;
  X, Y, Right, Up, Side, Bit, I, J, N, Checks, Count, Short, Plain: integer;
  Flip: boolean;
begin
  Data := nil;
  N := (16 * FVersion + 128) * FVersion + 64;
  if FVersion >= 2 then
  begin
    I := FVersion div 7 + 2;
    Dec(N, (25 * I - 10) * I - 55);
    if FVersion >= 7 then
      Dec(N, 36);
  end;
  N := N div 8;
  Raw := nil;
  SetLength(Raw, N);
  Bit := 0;
  Right := FSize - 1;
  while Right >= 1 do
  begin
    if Right = 6 then
      Right := 5;
    for Up := 0 to FSize - 1 do
      for Side := 0 to 1 do
      begin
        X := Right - Side;
        if (Right + 1) and 2 = 0 then
          Y := FSize - 1 - Up
        else
          Y := Up;
        if (Bit >= N * 8) or Fixed(X, Y) then
          Continue;
        case Mask of
          0: Flip := (X + Y) mod 2 = 0;
          1: Flip := Y mod 2 = 0;
          2: Flip := X mod 3 = 0;
          3: Flip := (X + Y) mod 3 = 0;
          4: Flip := (X div 3 + Y div 2) mod 2 = 0;
          5: Flip := (X * Y) mod 2 + (X * Y) mod 3 = 0;
          6: Flip := ((X * Y) mod 2 + (X * Y) mod 3) mod 2 = 0;
          else
            Flip := ((X + Y) mod 2 + (X * Y) mod 3) mod 2 = 0;
        end;
        if Cell(X, Y) <> Flip then
          Raw[Bit shr 3] := Raw[Bit shr 3] or ($80 shr (Bit and 7));
        Inc(Bit);
      end;
    Dec(Right, 2);
  end;
  // the blocks are mixed, and the last ones are a byte longer
  Checks := CheckBytes[Level, FVersion];
  Count := Blocks[Level, FVersion];
  Short := Count - N mod Count;
  Plain := N div Count - Checks;
  Parts := nil;
  SetLength(Parts, Count);
  for J := 0 to Count - 1 do
    SetLength(Parts[J], Plain + Ord(J >= Short) + Checks);
  Bit := 0;
  for I := 0 to Plain do
    for J := 0 to Count - 1 do
      if (I < Plain) or (J >= Short) then
      begin
        Parts[J][I] := Raw[Bit];
        Inc(Bit);
      end;
  for I := 0 to Checks - 1 do
    for J := 0 to Count - 1 do
    begin
      Parts[J][Length(Parts[J]) - Checks + I] := Raw[Bit];
      Inc(Bit);
    end;
  for J := 0 to Count - 1 do
  begin
    if not Repair(Parts[J], Checks) then
      Exit(False);
    Data := Concat(Data, Copy(Parts[J], 0, Length(Parts[J]) - Checks));
  end;
  Result := True;
end;

function TReader.Read(Limit: integer; Inverse: boolean): TStringArray;
const
  MostCorners = 150;
  // the size is a guess, so the ones beside it are tried too
  Nearby: array[0..4] of integer = (0, -1, 1, -2, 2);
var
  A, B, C: TCorner;
  I, J, K, Guess, Off, Level, Mask: integer;
  Data: TBytes;
  Text: string;
  DX, DY, EX, EY, D, E: double;
  Done: boolean;
begin
  Result := nil;
  FLimit := Limit;
  FInverse := Inverse;
  FindCorners;
  // a real one is three modules high, what looks like one seldom more than one
  J := 0;
  for I := 0 to High(FCorners) do
    if (FCorners[I].Seen >= FCorners[I].Module * 1.6) and (J < MostCorners) then
    begin
      FCorners[J] := FCorners[I];
      Inc(J);
    end;
  SetLength(FCorners, J);
  for I := 0 to High(FCorners) do
    for J := 0 to High(FCorners) do
      for K := 0 to High(FCorners) do
      begin
        if (I = J) or (I = K) or (J = K) then
          Continue;
        A := FCorners[I];
        B := FCorners[J];
        C := FCorners[K];
        if (Abs(A.Module - B.Module) > A.Module * 0.25 + 0.3) or (Abs(A.Module - C.Module) > A.Module * 0.25 + 0.3) then
          Continue;
        DX := B.X - A.X;
        DY := B.Y - A.Y;
        EX := C.X - A.X;
        EY := C.Y - A.Y;
        D := Hypot(DX, DY);
        E := Hypot(EX, EY);
        if (D < A.Module * 12) or (Abs(D - E) > D * 0.05 + 1) or (DX * EY - DY * EX <= 0) or (Abs(DX * EX + DY * EY) > D * E * 0.08) then
          Continue;
        Guess := Round((D / ((A.Module + B.Module + C.Module) / 3) + 7 - 17) / 4);
        Done := False;
        for Off in Nearby do
          if not Done and (Guess + Off in [1..40]) and Sample(A, B, C, Guess + Off) and Format(Level, Mask) and Codewords(Level, Mask, Data) then
          begin
            Text := TextOf(Data, FVersion);
            Done := Text <> '';
            if Done then
              Insert(Text, Result, Length(Result));
          end;
      end;
end;

function ReadQRCodes(const Gray: TBytes; Width, Height: integer): TStringArray;
var
  Reader: TReader;
  Limit: integer;
  Inverse: boolean;
begin
  Result := nil;
  if (Width <= 0) or (Height <= 0) or (Length(Gray) < int64(Width) * Height) then
    Exit;
  Reader := TReader.Create;
  try
    Reader.FGray := Gray;
    Reader.FWidth := Width;
    Reader.FHeight := Height;
    for Inverse in boolean do
      for Limit in [128, 80, 190] do
      begin
        Result := Reader.Read(Limit, Inverse);
        if Result <> nil then
          Exit;
      end;
  finally
    Reader.Free;
  end;
end;

initialization
  FillTables;
end.
