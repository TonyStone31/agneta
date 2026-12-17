unit NewCodes;

{$mode ObjFPC}{$H+}

// Puts scanned one-time codes into the vault. Each goes to the login it belongs
// to, or becomes an entry of its own.

interface

uses
  VaultStore, OneTimeCode;

type
  // for each code its login, or nil for a new entry
  TCodeHomes = array of TVaultEntry;

// Takes those out of Found that are in the vault already, and tells how many.
function DropKnownCodes(Vault: TVault; var Found: TCodeLabels): integer;
function HomesOf(Vault: TVault; const Found: TCodeLabels): TCodeHomes;
procedure StoreCodes(Vault: TVault; const Found: TCodeLabels; const Homes: TCodeHomes);

implementation

uses
  SysUtils, SiteMatch;

// The secret alone, however it was written down.
function SameSecret(const One, Two: string): boolean;
var
  A, B: TCodeSetup;
begin
  Result := ReadCodeSetup(One, A) and ReadCodeSetup(Two, B) and (Length(A.Secret) = Length(B.Secret)) and CompareMem(@A.Secret[0], @B.Secret[0], Length(A.Secret));
end;

function DropKnownCodes(Vault: TVault; var Found: TCodeLabels): integer;
var
  Entry: TVaultEntry;
  I: integer;
begin
  Result := 0;
  for I := High(Found) downto 0 do
    for Entry in Vault.Entries do
      if (Entry.Deleted = '') and SameSecret(Entry[efTOTP], Found[I].Setup) then
      begin
        Delete(Found, I, 1);
        Inc(Result);
        Break;
      end;
end;

// The one login of that name at that site; two of them are none.
function HomeOf(Vault: TVault; const Item: TCodeLabel): TVaultEntry;
var
  Entry: TVaultEntry;
  Site: string;

  function Plain(const S: string): string;
  begin
    Result := StringReplace(LowerCase(S), ' ', '', [rfReplaceAll]);
  end;

begin
  Result := nil;
  if Item.Issuer = '' then
    Exit;
  for Entry in Vault.Entries do
  begin
    Site := OwnerDomain(HostOf(Entry[efURL]));
    if (Entry.Deleted <> '') or (Entry.Kind <> ekLogin) or (Entry[efTOTP] <> '') or not SameText(Entry[efUsername], Item.Account) or
      ((Plain(Entry.Title) <> Plain(Item.Issuer)) and (Copy(Site, 1, Pos('.', Site + '.') - 1) <> Plain(Item.Issuer)) and (Site <> Plain(Item.Issuer))) then
      Continue;
    if Result <> nil then
      Exit(nil);
    Result := Entry;
  end;
end;

function HomesOf(Vault: TVault; const Found: TCodeLabels): TCodeHomes;
var
  I, J: integer;
begin
  Result := nil;
  SetLength(Result, Length(Found));
  for I := 0 to High(Found) do
  begin
    Result[I] := HomeOf(Vault, Found[I]);
    // two for one login: the second gets an entry of its own
    for J := 0 to I - 1 do
      if Result[J] = Result[I] then
        Result[I] := nil;
  end;
end;

procedure StoreCodes(Vault: TVault; const Found: TCodeLabels; const Homes: TCodeHomes);
var
  Entry: TVaultEntry;
  I: integer;
begin
  for I := 0 to High(Found) do
    if Homes[I] <> nil then
      Homes[I].Change(efTOTP, Found[I].Setup)
    else
    begin
      Entry := TVaultEntry.Create;
      Entry.Fill(efName, Found[I].Issuer);
      if Found[I].Issuer = '' then
        Entry.Fill(efName, Found[I].Account);
      Entry.Fill(efUsername, Found[I].Account);
      Entry.Fill(efTOTP, Found[I].Setup);
      Vault.Add(Entry);
    end;
end;

end.
