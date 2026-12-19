unit KeyVault;

{$mode ObjFPC}{$H+}

// Security keys as ways into a vault: adding one to the lock, and finding the
// slot a key that is plugged in opens. The windows are in frmmainu and
// frmtouchkeyu; this has no window, so the tests reach it.

interface

uses
  Classes, SysUtils, VaultCrypt, FidoKeys;

// How many security keys open the vault, and whether one of them wants its PIN.
function SecurityKeyCount(const Lock: TVaultLock): integer;
function AnyKeyWantsPin(const Lock: TVaultLock): boolean;
// A new credential on the key, made into a slot of the open Lock. Two touches.
procedure AddVaultKey(var Lock: TVaultLock; Line: TFidoLine; const Pin: string);
// The slot of Lock that this key opens, and its secret; -1 when none. Slots of
// other keys cost no touch. Pin '' tries the slots made without a PIN.
function FindVaultKey(const Lock: TVaultLock; Line: TFidoLine; const Pin: string; out Secret: TBytes): integer;

const
  FidoNoCredentials = $2E;

implementation

function IsKeySlot(Kind: TKeyKind): boolean;
begin
  Result := Kind in [kkTouch, kkPin];
end;

function SecurityKeyCount(const Lock: TVaultLock): integer;
var
  Key: TSecurityKey;
begin
  Result := 0;
  for Key in Lock.Keys do
    if IsKeySlot(Key.Kind) then
      Inc(Result);
end;

function AnyKeyWantsPin(const Lock: TVaultLock): boolean;
var
  Key: TSecurityKey;
begin
  Result := False;
  for Key in Lock.Keys do
    Result := Result or (Key.Kind = kkPin);
end;

procedure AddVaultKey(var Lock: TVaultLock; Line: TFidoLine; const Pin: string);
var
  Credential, Secret: TBytes;
begin
  Credential := NewVaultCredential(Line, Pin);
  Secret := VaultSecret(Line, Credential, Lock.KeySalt, Pin);
  try
    if Pin <> '' then
      AddSecurityKey(Lock, Credential, Secret, kkPin)
    else
      AddSecurityKey(Lock, Credential, Secret, kkTouch);
  finally
    FillChar(Secret[0], Length(Secret), 0);
  end;
end;

function FindVaultKey(const Lock: TVaultLock; Line: TFidoLine; const Pin: string; out Secret: TBytes): integer;
var
  I: integer;
  Wanted: TKeyKind;
begin
  Secret := nil;
  if Pin <> '' then
    Wanted := kkPin
  else
    Wanted := kkTouch;
  for I := 0 to High(Lock.Keys) do
    if Lock.Keys[I].Kind = Wanted then
    try
      Secret := VaultSecret(Line, Lock.Keys[I].Credential, Lock.KeySalt, Pin);
      Exit(I);
    except
      // a credential of another key: the next slot
      on E: EFidoKey do
        if E.Status <> FidoNoCredentials then
          raise;
    end;
  Result := -1;
end;

end.
