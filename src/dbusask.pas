unit DBusAsk;

{$mode ObjFPC}{$H+}

// Questions to other programs over D-Bus, and reading the answers.

interface

uses
  dbus;

// A connection of its own, or nil. Losing it does not end this program.
function OpenBus(Kind: DBusBusType): PDBusConnection;
function OpenBus(const Address: string): PDBusConnection;
procedure CloseBus(var Bus: PDBusConnection);

// The answer, or nil when none came in time or it was an error. The second
// one sends a number instead of texts, the third the ends of a range.
function AskBus(Bus: PDBusConnection; const Service, Path, Iface, Method: string; const Args: array of string; Wait: integer): PDBusMessage;
function AskBus(Bus: PDBusConnection; const Service, Path, Iface, Method: string; Arg: longword; Wait: integer): PDBusMessage;
function AskBus(Bus: PDBusConnection; const Service, Path, Iface, Method: string; First, Last: longint; Wait: integer): PDBusMessage;
// The same, for a single text. Empty when there is none.
function AskText(Bus: PDBusConnection; const Service, Path, Iface, Method: string; const Args: array of string; Wait: integer): string;

// To the first value of a message, and into a container. False when it is
// empty or none.
function FirstValue(Message: PDBusMessage; out Iter: DBusMessageIter): boolean;
function Enter(Iter: PDBusMessageIter; out Inside: DBusMessageIter): boolean;
// A value, or nothing when it is of another type.
function IterText(Iter: PDBusMessageIter): string;
function IterFlag(Iter: PDBusMessageIter; out Flag: boolean): boolean;
function IterNumber(Iter: PDBusMessageIter; Default: longint = 0): longint;

implementation

function Kept(Bus: PDBusConnection): PDBusConnection;
begin
  Result := Bus;
  if Bus <> nil then
    dbus_connection_set_exit_on_disconnect(Bus, 0);
end;

function OpenBus(Kind: DBusBusType): PDBusConnection;
begin
  Result := Kept(dbus_bus_get_private(Kind, nil));
end;

function OpenBus(const Address: string): PDBusConnection;
begin
  Result := Kept(dbus_connection_open_private(PChar(Address), nil));
end;

procedure CloseBus(var Bus: PDBusConnection);
begin
  if Bus = nil then
    Exit;
  dbus_connection_close(Bus);
  dbus_connection_unref(Bus);
  Bus := nil;
end;

// Takes the call.
function Answer(Bus: PDBusConnection; Call: PDBusMessage; Wait: integer): PDBusMessage;
begin
  Result := dbus_connection_send_with_reply_and_block(Bus, Call, Wait, nil);
  dbus_message_unref(Call);
end;

function AskBus(Bus: PDBusConnection; const Service, Path, Iface, Method: string; const Args: array of string; Wait: integer): PDBusMessage;
var
  Call: PDBusMessage;
  Iter: DBusMessageIter;
  S: string;
  P: PChar;
begin
  Call := dbus_message_new_method_call(PChar(Service), PChar(Path), PChar(Iface), PChar(Method));
  if Call = nil then
    Exit(nil);
  dbus_message_iter_init_append(Call, @Iter);
  for S in Args do
  begin
    P := PChar(S);
    dbus_message_iter_append_basic(@Iter, DBUS_TYPE_STRING, @P);
  end;
  Result := Answer(Bus, Call, Wait);
end;

function AskBus(Bus: PDBusConnection; const Service, Path, Iface, Method: string; Arg: longword; Wait: integer): PDBusMessage;
var
  Call: PDBusMessage;
  Iter: DBusMessageIter;
begin
  Call := dbus_message_new_method_call(PChar(Service), PChar(Path), PChar(Iface), PChar(Method));
  if Call = nil then
    Exit(nil);
  dbus_message_iter_init_append(Call, @Iter);
  dbus_message_iter_append_basic(@Iter, DBUS_TYPE_UINT32, @Arg);
  Result := Answer(Bus, Call, Wait);
end;

function AskBus(Bus: PDBusConnection; const Service, Path, Iface, Method: string; First, Last: longint; Wait: integer): PDBusMessage;
var
  Call: PDBusMessage;
  Iter: DBusMessageIter;
begin
  Call := dbus_message_new_method_call(PChar(Service), PChar(Path), PChar(Iface), PChar(Method));
  if Call = nil then
    Exit(nil);
  dbus_message_iter_init_append(Call, @Iter);
  dbus_message_iter_append_basic(@Iter, DBUS_TYPE_INT32, @First);
  dbus_message_iter_append_basic(@Iter, DBUS_TYPE_INT32, @Last);
  Result := Answer(Bus, Call, Wait);
end;

function AskText(Bus: PDBusConnection; const Service, Path, Iface, Method: string; const Args: array of string; Wait: integer): string;
var
  Reply: PDBusMessage;
  Iter: DBusMessageIter;
begin
  Result := '';
  Reply := AskBus(Bus, Service, Path, Iface, Method, Args, Wait);
  if Reply = nil then
    Exit;
  if FirstValue(Reply, Iter) then
    Result := IterText(@Iter);
  dbus_message_unref(Reply);
end;

function FirstValue(Message: PDBusMessage; out Iter: DBusMessageIter): boolean;
begin
  Iter := Default(DBusMessageIter);
  Result := dbus_message_iter_init(Message, @Iter) <> 0;
end;

function Enter(Iter: PDBusMessageIter; out Inside: DBusMessageIter): boolean;
begin
  Inside := Default(DBusMessageIter);
  Result := dbus_message_iter_get_arg_type(Iter) in [DBUS_TYPE_ARRAY, DBUS_TYPE_DICT_ENTRY, DBUS_TYPE_STRUCT, DBUS_TYPE_VARIANT];
  if not Result then
    Exit;
  dbus_message_iter_recurse(Iter, @Inside);
  Result := dbus_message_iter_get_arg_type(@Inside) <> DBUS_TYPE_INVALID;
end;

function IterText(Iter: PDBusMessageIter): string;
var
  P: PChar;
begin
  Result := '';
  if dbus_message_iter_get_arg_type(Iter) in [DBUS_TYPE_STRING, DBUS_TYPE_OBJECT_PATH] then
  begin
    dbus_message_iter_get_basic(Iter, @P);
    Result := P;
  end;
end;

function IterFlag(Iter: PDBusMessageIter; out Flag: boolean): boolean;
var
  Value: dbus_bool_t;
begin
  Value := 0;
  Result := dbus_message_iter_get_arg_type(Iter) = DBUS_TYPE_BOOLEAN;
  if Result then
    dbus_message_iter_get_basic(Iter, @Value);
  Flag := Value <> 0;
end;

function IterNumber(Iter: PDBusMessageIter; Default: longint): longint;
begin
  Result := Default;
  if dbus_message_iter_get_arg_type(Iter) in [DBUS_TYPE_INT32, DBUS_TYPE_UINT32] then
    dbus_message_iter_get_basic(Iter, @Result);
end;

end.
