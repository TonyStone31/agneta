  // BlueZ and the Bluetooth sockets of the Linux kernel; included by bluelink.pas.

const
  BTPROTO_L2CAP = 0;
  BTPROTO_RFCOMM = 3;
  SOL_BLUETOOTH = 274;
  BT_SECURITY = 4;
  BT_SECURITY_MEDIUM = 2;
  SDP_PSM = 1;

type
  TL2capAddress = packed record
    Family, Psm: word;
    Address: TRadioAddress;
    Cid: word;
    Kind, Unused: byte;
  end;

  TRfcommAddress = packed record
    Family: word;
    Address: TRadioAddress;
    Channel, Unused: byte;
  end;

// Asks the phone on which channel Agneta listens; it is another one each time.
function FindChannel(const Address: TRadioAddress; Service: TPhoneService; out Near: boolean): integer;
const
  Head: array[0..7] of byte = ($06, $00, $01, $00, $1B, $35, $11, $1C);
  // at most 1024 bytes; only the list of protocols; from the start
  Tail: array[0..7] of byte = ($04, $00, $35, $03, $09, $00, $04, $00);
var
  Socket, Got: longint;
  Target: TL2capAddress;
  Question: array[0..31] of byte;
  Answer: TBytes;
  Wait: TTimeVal;
begin
  Result := 0;
  Near := False;
  Socket := fpSocket(AF_BLUETOOTH, SOCK_SEQPACKET, BTPROTO_L2CAP);
  if Socket < 0 then
    Exit;
  try
    Target := Default(TL2capAddress);
    Target.Family := AF_BLUETOOTH;
    Target.Psm := NtoLE(word(SDP_PSM));
    Target.Address := Address;
    Wait.tv_sec := 5;
    Wait.tv_usec := 0;
    fpSetSockOpt(Socket, SOL_SOCKET, SO_RCVTIMEO, @Wait, SizeOf(Wait));
    if fpConnect(Socket, @Target, SizeOf(Target)) <> 0 then
    begin
      DiagFmt('Phone: no answer to the question for the channel (error %d).', [fpGetErrno]);
      Exit;
    end;
    Near := True;
    Move(Head, Question[0], 8);
    Move(ServiceIDs[Service], Question[8], 16);
    Move(Tail, Question[24], 8);
    if fpSend(Socket, @Question, SizeOf(Question), MSG_NOSIGNAL) <> SizeOf(Question) then
      Exit;
    Answer := nil;
    SetLength(Answer, 2048);
    Got := fpRecv(Socket, @Answer[0], Length(Answer), 0);
    if Got > 0 then
    begin
      SetLength(Answer, Got);
      Result := ChannelInAnswer(Answer);
    end;
    if Result = 0 then
      DiagFmt('Phone: reached, but Agneta does not listen there (%d bytes of answer).', [Got]);
  finally
    CloseSocket(Socket);
  end;
end;

function Connected(Socket: longint; Target: psockaddr; Size: integer): TPhoneStream;
begin
  Result := nil;
  if fpConnect(Socket, Target, Size) = 0 then
    Result := TPhoneStream.Create(Socket)
  else
  begin
    DiagFmt('Phone: the line did not open (error %d).', [fpGetErrno]);
    CloseSocket(Socket);
  end;
end;

{$IFDEF PHONETEST}
// The phone of a test listens on a port of this computer.
function CallPhone(const Address: string; Service: TPhoneService; out Near: boolean): TPhoneStream;
var
  Target: TInetSockAddr;
begin
  Target := Default(TInetSockAddr);
  Target.sin_family := AF_INET;
  Target.sin_port := htons(47321);
  Target.sin_addr := StrToNetAddr('127.0.0.1');
  Result := Connected(fpSocket(AF_INET, SOCK_STREAM, 0), @Target, SizeOf(Target));
  Near := Result <> nil;
end;

function PhoneSignal(const Address: string; out Level: integer): boolean;
begin
  Level := 0;
  Result := False;
end;

function KnownPhones: TKnownPhones;
begin
  SetLength(Result, 1);
  Result[0].Address := '00:00:00:00:00:00';
  Result[0].Name := 'Test phone';
end;

function BluetoothWorks: boolean;
begin
  Result := True;
end;
{$ELSE}

function CallPhone(const Address: string; Service: TPhoneService; out Near: boolean): TPhoneStream;
var
  Target: TRfcommAddress;
  Radio: TRadioAddress;
  Channel, Socket: longint;
  Security: array[0..1] of byte;
begin
  Result := nil;
  Near := False;
  if not ParseAddress(Address, Radio) then
    Exit;
  Channel := FindChannel(Radio, Service, Near);
  if Channel = 0 then
    Exit;
  Socket := fpSocket(AF_BLUETOOTH, SOCK_STREAM, BTPROTO_RFCOMM);
  if Socket < 0 then
    Exit;
  Security[0] := BT_SECURITY_MEDIUM;
  Security[1] := 0;
  fpSetSockOpt(Socket, SOL_BLUETOOTH, BT_SECURITY, @Security, SizeOf(Security));
  Target := Default(TRfcommAddress);
  Target.Family := AF_BLUETOOTH;
  Target.Address := Radio;
  Target.Channel := Channel;
  Result := Connected(Socket, @Target, SizeOf(Target));
end;

// The kernel lets everybody ask the radio for this.
function PhoneSignal(const Address: string; out Level: integer): boolean;
const
  BTPROTO_HCI = 1;
  SOL_HCI = 0;
  HCI_FILTER = 2;
  HCIGETCONNINFO = $800448D5;
  ReadRssi = $1405;
type
  THciAddress = packed record
    Family, Device, Channel: word;
  end;

  TFilter = packed record
    Kinds: longword;
    Events: array[0..1] of longword;
    Opcode, Unused: word;
  end;

  TConnection = packed record
    Address: TRadioAddress;
    Kind, Unused: byte;
    Handle: word;
    Rest: array[0..13] of byte;
  end;
var
  Radio: TRadioAddress;
  Target: THciAddress;
  Filter: TFilter;
  Connection: TConnection;
  Command: array[0..5] of byte;
  Answer: array[0..63] of byte;
  Wait: TTimeVal;
  Socket, Device: longint;
begin
  Result := False;
  Level := 0;
  if not ParseAddress(Address, Radio) then
    Exit;
  for Device := 0 to 3 do
  begin
    Socket := fpSocket(AF_BLUETOOTH, SOCK_RAW, BTPROTO_HCI);
    if Socket < 0 then
      Exit;
    try
      Target.Family := AF_BLUETOOTH;
      Target.Device := Device;
      Target.Channel := 0;
      if fpBind(Socket, @Target, SizeOf(Target)) <> 0 then
        Continue;
      Connection := Default(TConnection);
      Connection.Address := Radio;
      Connection.Kind := 1;
      if fpIOCtl(Socket, HCIGETCONNINFO, @Connection) <> 0 then
        Continue;
      Filter := Default(TFilter);
      Filter.Kinds := 1 shl 4;
      Filter.Events[0] := 1 shl 14;
      Filter.Opcode := NtoLE(word(ReadRssi));
      fpSetSockOpt(Socket, SOL_HCI, HCI_FILTER, @Filter, SizeOf(Filter));
      Wait.tv_sec := 1;
      Wait.tv_usec := 0;
      fpSetSockOpt(Socket, SOL_SOCKET, SO_RCVTIMEO, @Wait, SizeOf(Wait));
      Command[0] := 1;
      Command[1] := Lo(word(ReadRssi));
      Command[2] := Hi(word(ReadRssi));
      Command[3] := 2;
      Command[4] := Lo(Connection.Handle);
      Command[5] := Hi(Connection.Handle);
      if fpSend(Socket, @Command, SizeOf(Command), MSG_NOSIGNAL) <> SizeOf(Command) then
        Exit;
      // 4, event 14, length, count, opcode, status, handle, level
      if (fpRecv(Socket, @Answer, SizeOf(Answer), 0) >= 10) and (Answer[6] = 0) then
      begin
        Level := shortint(Answer[9]);
        Exit(True);
      end;
      Exit;
    finally
      CloseSocket(Socket);
    end;
  end;
end;

type
  TDevice = record
    Phone: TKnownPhone;
    Icon: string;
    Paired: boolean;
  end;

procedure ReadDevice(Properties: PDBusMessageIter; var Device: TDevice);
var
  List, Pair, Value: DBusMessageIter;
  Name: string;
begin
  if Enter(Properties, List) then
    repeat
      if not Enter(@List, Pair) then
        Continue;
      Name := IterText(@Pair);
      if (dbus_message_iter_next(@Pair) = 0) or not Enter(@Pair, Value) then
        Continue;
      case Name of
        'Address': Device.Phone.Address := IterText(@Value);
        'Alias': Device.Phone.Name := IterText(@Value);
        'Icon': Device.Icon := IterText(@Value);
        'Paired': IterFlag(@Value, Device.Paired);
      end;
    until dbus_message_iter_next(@List) = 0;
end;

// All objects of BlueZ: path -> interface -> property -> value.
function AskBlueZ(out Phones: TKnownPhones): boolean;
var
  Bus: PDBusConnection;
  Reply: PDBusMessage;
  Top, Paths, Path, Interfaces, Item: DBusMessageIter;
  Device: TDevice;
begin
  Result := False;
  Phones := nil;
  Bus := OpenBus(DBUS_BUS_SYSTEM);
  if Bus = nil then
    Exit;
  Reply := AskBus(Bus, 'org.bluez', '/', 'org.freedesktop.DBus.ObjectManager', 'GetManagedObjects', [], 3000);
  if Reply <> nil then
  begin
    if FirstValue(Reply, Top) and Enter(@Top, Paths) then
      repeat
        if not Enter(@Paths, Path) or (dbus_message_iter_next(@Path) = 0) or not Enter(@Path, Interfaces) then
          Continue;
        repeat
          if not Enter(@Interfaces, Item) then
            Continue;
          case IterText(@Item) of
            'org.bluez.Adapter1': Result := True;
            'org.bluez.Device1':
            begin
              Device := Default(TDevice);
              if dbus_message_iter_next(@Item) <> 0 then
                ReadDevice(@Item, Device);
              // a headset or a mouse is left alone
              if Device.Paired and ((Device.Icon = 'phone') or (Device.Icon = '')) then
                Insert(Device.Phone, Phones, MaxInt);
            end;
          end;
        until dbus_message_iter_next(@Interfaces) = 0;
      until dbus_message_iter_next(@Paths) = 0;
    dbus_message_unref(Reply);
  end;
  CloseBus(Bus);
end;

function KnownPhones: TKnownPhones;
begin
  AskBlueZ(Result);
end;

function BluetoothWorks: boolean;
var
  Phones: TKnownPhones;
begin
  Result := AskBlueZ(Phones);
end;
{$ENDIF}
