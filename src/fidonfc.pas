unit FidoNfc;

{$mode ObjFPC}{$H+}

// A security key held to the phone. Over NFC the CTAP2 commands travel in
// ISO 7816 APDUs: the FIDO applet is chosen first, a long command goes in
// pieces of up to 255 bytes, and a long answer is fetched in pieces with GET
// RESPONSE. Holding the key there counts as the touch.

interface

uses
  SysUtils, FidoKeys;

type
  // Sends one APDU to the key and gives its answer, the two status bytes last.
  TApduExchange = function(const Apdu: TBytes): TBytes of object;

  { TNfcLine }

  TNfcLine = class(TFidoLine)
  private
    FExchange: TApduExchange;
    FChosen: boolean;
    function Transmit(const Apdu: TBytes; out Status: word): TBytes;
    procedure Choose;
  public
    constructor Create(Exchange: TApduExchange);
    function Ask(Command: byte; const Parameters: TBytes): TBytes; override;
  end;

const
  // the name of the FIDO applet on the key
  FidoApplet: array[0..7] of byte = ($A0, $00, $00, $06, $47, $2F, $00, $01);
  ApduOk = $9000;
  ApduWorking = $9100;   // the key is still at it; ask for the answer again
  MostPerApdu = 255;

implementation

const
  NfcCtapMessage = $10;
  NfcCtapGetResponse = $11;
  LongestWait = 30000;
  NotFido = 'That is no FIDO2 security key, or it was taken away too soon.';

constructor TNfcLine.Create(Exchange: TApduExchange);
begin
  inherited Create;
  FExchange := Exchange;
end;

// One APDU and its whole answer: when the key says 61xx, the rest is fetched.
function TNfcLine.Transmit(const Apdu: TBytes; out Status: word): TBytes;
var
  Answer: TBytes;
begin
  Result := nil;
  Answer := FExchange(Apdu);
  repeat
    if Length(Answer) < 2 then
      raise EFidoKey.Create(NotFido);
    Status := (Answer[High(Answer) - 1] shl 8) or Answer[High(Answer)];
    Result := Concat(Result, Copy(Answer, 0, Length(Answer) - 2));
    if Hi(Status) <> $61 then
      Break;
    Answer := FExchange(TBytes.Create($00, $C0, $00, $00, Lo(Status)));
  until False;
end;

procedure TNfcLine.Choose;
var
  Status: word;
begin
  Transmit(Concat(TBytes.Create($00, $A4, $04, $00, Length(FidoApplet)), TBytes.Create(FidoApplet[0], FidoApplet[1], FidoApplet[2],
    FidoApplet[3], FidoApplet[4], FidoApplet[5], FidoApplet[6], FidoApplet[7]), TBytes.Create($00)), Status);
  if Status <> ApduOk then
    raise EFidoKey.Create(NotFido);
  FChosen := True;
end;

function TNfcLine.Ask(Command: byte; const Parameters: TBytes): TBytes;
var
  Message, Piece: TBytes;
  At, Size: integer;
  Status: word;
  Started: QWord;
begin
  if not FChosen then
    Choose;
  Message := Concat(TBytes.Create(Command), Parameters);
  // every piece but the last says more follows (CLA $90)
  At := 0;
  while Length(Message) - At > MostPerApdu do
  begin
    Piece := Concat(TBytes.Create($90, NfcCtapMessage, $00, $00, MostPerApdu), Copy(Message, At, MostPerApdu));
    Transmit(Piece, Status);
    if Status <> ApduOk then
      raise EFidoKey.Create(NotFido);
    Inc(At, MostPerApdu);
  end;
  Size := Length(Message) - At;
  Result := Transmit(Concat(TBytes.Create($80, NfcCtapMessage, $00, $00, Size), Copy(Message, At, Size), TBytes.Create($00)), Status);
  Started := GetTickCount64;
  while Status = ApduWorking do
  begin
    if FCanceled then
      raise EFidoKey.CreateStatus(FidoCanceled);
    if GetTickCount64 - Started > LongestWait then
      raise EFidoKey.CreateStatus($27);
    Sleep(100);
    Result := Transmit(TBytes.Create($80, NfcCtapGetResponse, $00, $00, $00), Status);
  end;
  if Status <> ApduOk then
    raise EFidoKey.Create(NotFido);
  if Length(Result) = 0 then
    raise EFidoKey.Create(NotFido);
  if Result[0] <> 0 then
    raise EFidoKey.CreateStatus(Result[0]);
  Delete(Result, 0, 1);
end;

end.
