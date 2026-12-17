unit PasswordAudit;

{$mode ObjFPC}{$H+}

// Finds the entries whose password deserves a change. Nothing leaves the
// computer.

interface

uses
  Classes, SysUtils, VaultStore;

type
  TAuditProblem = (apReused, apWeak, apOld, apAgeUnknown);
  TAuditProblems = set of TAuditProblem;

  TAuditItem = record
    Entry: TVaultEntry;
    Problems: TAuditProblems;
    SharedWith: integer;   // other entries with the same password
    AgeDays: integer;      // -1 when nobody knows
  end;

  TAuditItems = array of TAuditItem;

// The entries with a problem, the most pressing first. Passwords older than
// MaxAgeDays count as old; 0 turns that check off.
function AuditPasswords(Vault: TVault; MaxAgeDays: integer): TAuditItems;
function DescribeAudit(const Item: TAuditItem): string;

implementation

uses
  DateUtils, CoreProcs;

const
  // in bits; a site that stores passwords badly loses less than this in days
  WeakBelow = 60;

function Pressing(const Item: TAuditItem): integer;
begin
  Result := 0;
  if apReused in Item.Problems then Inc(Result, 8);
  if apWeak in Item.Problems then Inc(Result, 4);
  if apOld in Item.Problems then Inc(Result, 2);
  if apAgeUnknown in Item.Problems then Inc(Result, 1);
end;

function AuditPasswords(Vault: TVault; MaxAgeDays: integer): TAuditItems;
var
  E, Other: TVaultEntry;
  Item: TAuditItem;
  I: integer;
begin
  Result := nil;
  for E in Vault.Entries do
  begin
    if (E.Deleted <> '') or (E[efPassword] = '') then
      Continue;
    Item := Default(TAuditItem);
    Item.Entry := E;
    for Other in Vault.Entries do
      if (Other <> E) and (Other.Deleted = '') and (Other[efPassword] = E[efPassword]) then
        Inc(Item.SharedWith);
    if Item.SharedWith > 0 then
      Include(Item.Problems, apReused);
    if CalculatePasswordStrength(E[efPassword]) < WeakBelow then
      Include(Item.Problems, apWeak);
    Item.AgeDays := -1;
    if E.PasswordSet <> '' then
      Item.AgeDays := Trunc(LocalTimeToUniversal(Now) - StampToUtc(E.PasswordSet));
    if MaxAgeDays > 0 then
      if Item.AgeDays < 0 then
        Include(Item.Problems, apAgeUnknown)
      else if Item.AgeDays >= MaxAgeDays then
        Include(Item.Problems, apOld);
    if Item.Problems = [] then
      Continue;
    I := Length(Result);
    while (I > 0) and (Pressing(Result[I - 1]) < Pressing(Item)) do
      Dec(I);
    Insert(Item, Result, I);
  end;
end;

function DescribeAudit(const Item: TAuditItem): string;

  procedure Say(const S: string);
  begin
    if Result <> '' then
      Result := Result + ', ';
    Result := Result + S;
  end;

begin
  Result := '';
  if apReused in Item.Problems then
    if Item.SharedWith = 1 then
      Say('same as 1 other')
    else
      Say(Format('same as %d others', [Item.SharedWith]));
  if apWeak in Item.Problems then
    Say('weak');
  if apOld in Item.Problems then
    if Item.AgeDays >= 365 then
      Say(Format('%.1f years old', [Item.AgeDays / 365.25]))
    else
      Say(Format('%d days old', [Item.AgeDays]));
  if apAgeUnknown in Item.Problems then
    Say('age unknown');
end;

end.
