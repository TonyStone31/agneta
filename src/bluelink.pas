unit BlueLink;

{$mode ObjFPC}{$H+}
{$IFDEF LINUX}{$DEFINE BLUETOOTH}{$ENDIF}
{$IFDEF MSWINDOWS}{$DEFINE BLUETOOTH}{$ENDIF}

// Reaches the phone over Bluetooth. The phone listens, and this computer calls
// it on one of the phones paired in the system's Bluetooth settings. Each
// system has its part in an include: bluelinklinux.inc, bluelinkwin.inc. A
// system without one gets no phone.

interface

uses
  Classes, SysUtils, SSockets;

type
  TKnownPhone = record
    Address: string;   // 01:23:45:67:89:AB
    Name: string;
  end;
  TKnownPhones = array of TKnownPhone;

  { TPhoneStream }

  // Writes a little at a time. Linux takes all of one write into memory before
  // it sends any of it. More than half of the room it has for Bluetooth, 11
  // packets, and it waits for itself, 30 seconds each time.
  TPhoneStream = class(TSocketStream)
  public
    function Write(const Buffer; Count: longint): longint; override;
    // Ends a read that waits in another thread.
    procedure Wake;
    function HasNews(WaitMS: integer): boolean;
  end;

  // The second one is for the line that stays open.
  TPhoneService = (svTalk, svHold);

const
  MostAtOnce = 2048;
  // Whether this system has its part; the radio may still be off.
  PhoneCanConnect = {$IFDEF BLUETOOTH}True{$ELSE}False{$ENDIF};

function BluetoothWorks: boolean;
// Phones that were paired in the system's Bluetooth settings.
function KnownPhones: TKnownPhones;
// Nil when the phone is out of reach or Agneta does not run there.
// Near says whether the phone itself answered, with or without Agneta.
function CallPhone(const Address: string; Service: TPhoneService; out Near: boolean): TPhoneStream;
// How strong the radio hears a phone that is connected, in decibels. 0 is fine
// and -20 is weak.
function PhoneSignal(const Address: string; out Level: integer): boolean;

// The channel in the phone's answer about its services, or 0.
function ChannelInAnswer(const Answer: TBytes): integer;

implementation

{$IFDEF LINUX}
uses
  BaseUnix, Sockets, dbus, DBusAsk, DiagLog;
{$ENDIF}
{$IFDEF MSWINDOWS}
uses
  Windows, WinSock2, Sockets, DiagLog;
{$ENDIF}

const
  // the UUIDs in ListenService.kt
  ServiceIDs: array[TPhoneService, 0..15] of byte = (
    ($A6, $E0, $B1, $F2, $5C, $1D, $4D, $0E, $9B, $57, $41, $47, $4E, $45, $54, $41),
    ($A6, $E0, $B1, $F3, $5C, $1D, $4D, $0E, $9B, $57, $41, $47, $4E, $45, $54, $41));

  { TPhoneStream }

function TPhoneStream.Write(const Buffer; Count: longint): longint;
begin
  if Count > MostAtOnce then
    Count := MostAtOnce;
  Result := inherited Write(Buffer, Count);
end;

// Free Pascal 3.2, which the other systems may have, does not know these two.
procedure TPhoneStream.Wake;
begin
  {$IFDEF BLUETOOTH}
  WakeBlockedRead;
{$ENDIF}
end;

function TPhoneStream.HasNews(WaitMS: integer): boolean;
begin
  Result := {$IFDEF BLUETOOTH} CanRead(WaitMS) {$ELSE} False {$ENDIF};
end;

function ChannelInAnswer(const Answer: TBytes): integer;
const
  // a list with the UUID of RFCOMM; the channel comes after it, as one byte
  Rfcomm: array[0..5] of byte = ($35, $05, $19, $00, $03, $08);
var
  I: integer;
begin
  for I := 0 to High(Answer) - Length(Rfcomm) do
    if CompareMem(@Answer[I], @Rfcomm[0], Length(Rfcomm)) and (Answer[I + Length(Rfcomm)] in [1..30]) then
      Exit(Answer[I + Length(Rfcomm)]);
  Result := 0;
end;

{$IFDEF BLUETOOTH}

type
  // in the order the radio sends them, the last part of the address first
  TRadioAddress = array[0..5] of byte;

function ParseAddress(const Text: string; out Address: TRadioAddress): boolean;
var
  I, N: integer;
begin
  Address := Default(TRadioAddress);
  Result := Length(Text) = 17;
  for I := 0 to 5 do
    if Result then
    begin
      Result := TryStrToInt('$' + Copy(Text, 1 + I * 3, 2), N);
      if Result then
        Address[5 - I] := N;
    end;
end;

{$IFDEF LINUX}
{$I bluelinklinux.inc}
{$ELSE}
{$I bluelinkwin.inc}
{$ENDIF}

{$ELSE}

function BluetoothWorks: boolean;
begin
  Result := False;
end;

function KnownPhones: TKnownPhones;
begin
  Result := nil;
end;

function CallPhone(const Address: string; Service: TPhoneService; out Near: boolean): TPhoneStream;
begin
  Result := nil;
  Near := False;
end;

function PhoneSignal(const Address: string; out Level: integer): boolean;
begin
  Level := 0;
  Result := False;
end;

{$ENDIF}

{$IFDEF MSWINDOWS}
initialization
  LoadBthProps;
{$ENDIF}

end.
