  // Winsock for the line and bthprops for the paired phones; included by
  // bluelink.pas. As on Linux, the computer asks the phone for the channel of
  // the service first, so that it knows whether the phone itself answered.

const
  AF_BTH = 32;
  BTHPROTO_RFCOMM = 3;
  NS_BTH = 16;
  SOL_RFCOMM = BTHPROTO_RFCOMM;
  SO_BTH_ENCRYPT = 2;
  NoMoreItems = 259;

type
  TBthAddress = packed record
    Family: word;
    Address: QWord;
    Service: TGUID;
    Port: longword;
  end;
  PBthAddress = ^TBthAddress;

  {$PUSH}{$PACKRECORDS C}
  TFindRadioParams = record
    Size: DWORD;
  end;

  TDeviceSearchParams = record
    Size: DWORD;
    ReturnAuthenticated, ReturnRemembered, ReturnUnknown, ReturnConnected, IssueInquiry: BOOL;
    TimeoutMultiplier: byte;
    Radio: THandle;
  end;

  TDeviceInfo = record
    Size: DWORD;
    Address: QWord;
    DeviceClass: ULONG;
    Connected, Remembered, Authenticated: BOOL;
    LastSeen, LastUsed: TSystemTime;
    Name: array[0..247] of widechar;
  end;
  {$POP}

var
  FindFirstRadio: function(Params: Pointer; out Radio: THandle): THandle; stdcall;
  FindRadioClose: function(Find: THandle): BOOL; stdcall;
  FindFirstDevice: function(const Params: TDeviceSearchParams; var Info: TDeviceInfo): THandle; stdcall;
  FindNextDevice: function(Find: THandle; var Info: TDeviceInfo): BOOL; stdcall;
  FindDeviceClose: function(Find: THandle): BOOL; stdcall;
  // what the diagnostic log said last, so that a timer does not fill it
  RadioSaid, PhonesSaid: integer;

// Part of every Windows with a desktop; loaded at run time all the same, so
// that the program starts where it is missing.
procedure LoadBthProps;
var
  Lib: HMODULE;
begin
  RadioSaid := -1;
  PhonesSaid := -1;
  Lib := LoadLibrary('bthprops.cpl');
  if Lib = 0 then
    Exit;
  Pointer(FindRadioClose) := GetProcAddress(Lib, 'BluetoothFindRadioClose');
  Pointer(FindFirstDevice) := GetProcAddress(Lib, 'BluetoothFindFirstDevice');
  Pointer(FindNextDevice) := GetProcAddress(Lib, 'BluetoothFindNextDevice');
  Pointer(FindDeviceClose) := GetProcAddress(Lib, 'BluetoothFindDeviceClose');
  if Assigned(FindRadioClose) and Assigned(FindFirstDevice) and Assigned(FindNextDevice) and Assigned(FindDeviceClose) then
    Pointer(FindFirstRadio) := GetProcAddress(Lib, 'BluetoothFindFirstRadio');
end;

function AddressText(Address: QWord): string;
var
  I: integer;
begin
  Result := '';
  for I := 5 downto 0 do
  begin
    Result := Result + IntToHex((Address shr (8 * I)) and $FF, 2);
    if I > 0 then
      Result := Result + ':';
  end;
end;

function ServiceGUID(Service: TPhoneService): TGUID;
var
  ID: array[0..15] of byte;
begin
  ID := ServiceIDs[Service];
  Result.D1 := (longword(ID[0]) shl 24) or (longword(ID[1]) shl 16) or (longword(ID[2]) shl 8) or ID[3];
  Result.D2 := (ID[4] shl 8) or ID[5];
  Result.D3 := (ID[6] shl 8) or ID[7];
  Move(ID[8], Result.D4, 8);
end;

// One question to the device about a service, asked afresh. 0 when it has
// the service, with its channel; WSA_E_NO_MORE when it has not; else the error.
function AskService(const Address: string; const ID: TGUID; out Channel: integer): integer;
var
  Query: TWSAQuerySetW;
  Answer: array[0..511] of QWord;
  Found: PWSAQuerySetW;
  Size, Port: DWORD;
  Lookup: THandle;
  Context: unicodestring;
begin
  Channel := 0;
  Context := unicodestring('(' + Address + ')');
  Query := Default(TWSAQuerySetW);
  Query.dwSize := SizeOf(Query);
  Query.lpServiceClassId := @ID;
  Query.dwNameSpace := NS_BTH;
  Query.lpszContext := pwidechar(Context);
  if WSALookupServiceBeginW(@Query, LUP_FLUSHCACHE, @Lookup) <> 0 then
    Exit(WSAGetLastError);
  try
    Size := SizeOf(Answer);
    Found := PWSAQuerySetW(@Answer);
    // the device answered; the list is empty
    if WSALookupServiceNextW(Lookup, LUP_RETURN_ADDR, Size, Found) <> 0 then
      Exit(WSA_E_NO_MORE);
    if (Found^.dwNumberOfCsAddrs > 0) and (Found^.lpcsaBuffer <> nil) and (Found^.lpcsaBuffer^.RemoteAddr.lpSockaddr <> nil) then
    begin
      Port := PBthAddress(Found^.lpcsaBuffer^.RemoteAddr.lpSockaddr)^.Port;
      // a port it does not give, BT_PORT_ANY, is all ones
      if (Port >= 1) and (Port <= 30) then
        Channel := Port;
    end;
    if Channel in [1..30] then
      Result := 0
    else
    begin
      Channel := 0;
      Result := WSA_E_NO_MORE;
    end;
  finally
    WSALookupServiceEnd(Lookup);
  end;
end;

// Asks the phone on which channel Agneta listens; it is another one each time.
// A phone that is away makes the question fail; one that answers without
// Agneta gives an empty list.
function FindChannel(const Address: string; Service: TPhoneService; out Near: boolean): integer;
var
  Error: integer;
begin
  Error := AskService(Address, ServiceGUID(Service), Result);
  Near := (Error = 0) or (Error = WSA_E_NO_MORE);
  if Error = 0 then
    DiagFmt('Phone: Agneta listens on channel %d.', [Result])
  else if Error = WSA_E_NO_MORE then
    Diag('Phone: reached, but Agneta does not listen there.')
  else if Error <> 0 then
    DiagFmt('Phone: no answer to the question for the channel (error %d).', [Error]);
end;

function CallPhone(const Address: string; Service: TPhoneService; out Near: boolean): TPhoneStream;
var
  Target: TBthAddress;
  Radio: TRadioAddress;
  Channel, Socket: longint;
  Encrypt: longword;
begin
  Result := nil;
  Near := False;
  if not ParseAddress(Address, Radio) then
    Exit;
  Channel := FindChannel(Address, Service, Near);
  if Channel = 0 then
    Exit;
  Socket := fpSocket(AF_BTH, SOCK_STREAM, BTHPROTO_RFCOMM);
  if Socket < 0 then
  begin
    DiagFmt('Phone: no Bluetooth socket (error %d).', [SocketError]);
    Exit;
  end;
  // as BT_SECURITY_MEDIUM on Linux; the phone is paired, so nothing is asked
  Encrypt := 1;
  fpSetSockOpt(Socket, SOL_RFCOMM, SO_BTH_ENCRYPT, @Encrypt, SizeOf(Encrypt));
  Target := Default(TBthAddress);
  Target.Family := AF_BTH;
  Move(Radio, Target.Address, SizeOf(Radio));
  Target.Port := Channel;
  if fpConnect(Socket, psockaddr(@Target), SizeOf(Target)) = 0 then
    Result := TPhoneStream.Create(Socket)
  else
  begin
    DiagFmt('Phone: the line did not open (error %d).', [SocketError]);
    CloseSocket(Socket);
  end;
end;

// Windows tells no program how strong it hears a phone over classic Bluetooth.
// The line that breaks and the phone that feels it is carried away remain.
function PhoneSignal(const Address: string; out Level: integer): boolean;
begin
  Level := 0;
  Result := False;
end;

function KnownPhones: TKnownPhones;
var
  Search: TDeviceSearchParams;
  Info: TDeviceInfo;
  Find: THandle;
  Phone: TKnownPhone;
  Error: DWORD;
  Params: TFindRadioParams;
  Radio, RadioFind: THandle;
begin
  Result := nil;
  if not Assigned(FindFirstRadio) then
    Exit;
  Search := Default(TDeviceSearchParams);
  Search.Size := SizeOf(Search);
  Search.ReturnAuthenticated := True;
  Info := Default(TDeviceInfo);
  Info.Size := SizeOf(Info);
  Find := FindFirstDevice(Search, Info);
  Radio := 0;
  if Find = 0 then
  begin
    Error := GetLastError;
    // some drivers list the devices only when asked with their radio
    if Error <> NoMoreItems then
    begin
      Params.Size := SizeOf(Params);
      RadioFind := FindFirstRadio(@Params, Radio);
      if RadioFind <> 0 then
      begin
        FindRadioClose(RadioFind);
        Search.Radio := Radio;
        Info := Default(TDeviceInfo);
        Info.Size := SizeOf(Info);
        Find := FindFirstDevice(Search, Info);
        if Find = 0 then
          Error := GetLastError;
      end;
    end;
  end;
  if Find = 0 then
  begin
    if Radio <> 0 then
      CloseHandle(Radio);
    // codes from Windows can be past what an integer holds
    if (Error <> NoMoreItems) and (PhonesSaid <> -2) then
      DiagFmt('Phone: the paired devices could not be listed (error $%s).', [IntToHex(Error, 8)]);
    PhonesSaid := -2;
    Exit;
  end;
  try
    repeat
      // a headset or a mouse is left alone: phones, and the ones that do not say
      if Info.Authenticated and (((Info.DeviceClass shr 8) and $1F) in [0, 2, $1F]) then
      begin
        Phone.Address := AddressText(Info.Address);
        Phone.Name := UTF8Encode(unicodestring(pwidechar(@Info.Name[0])));
        Insert(Phone, Result, MaxInt);
      end;
      Info.Size := SizeOf(Info);
    until not FindNextDevice(Find, Info);
  finally
    FindDeviceClose(Find);
    if Radio <> 0 then
      CloseHandle(Radio);
  end;
  if PhonesSaid <> Length(Result) then
    DiagFmt('Phone: %d paired phones.', [Length(Result)]);
  PhonesSaid := Length(Result);
end;

// False as well when the radio is switched off.
function BluetoothWorks: boolean;
var
  Params: TFindRadioParams;
  Radio, Find: THandle;
begin
  Result := False;
  if Assigned(FindFirstRadio) then
  begin
    Params.Size := SizeOf(Params);
    Find := FindFirstRadio(@Params, Radio);
    if Find <> 0 then
    begin
      CloseHandle(Radio);
      FindRadioClose(Find);
      Result := True;
    end;
  end;
  if (Ord(Result) <> RadioSaid) and Result then
    Diag('Phone: a Bluetooth radio is there.')
  else if Ord(Result) <> RadioSaid then
    Diag('Phone: no Bluetooth radio.');
  RadioSaid := Ord(Result);
end;
