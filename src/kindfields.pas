unit KindFields;

{$mode ObjFPC}{$H+}

// The boxes an entry has because it is a payment card or a person, between its
// name and its notes. It looks like the boxes of a login, and the window that
// owns it does the copying and the saving.

interface

uses
  Classes, SysUtils, Controls, ExtCtrls, StdCtrls, Buttons, VaultStore;

type
  // Secret copies are cleared from the clipboard after a while.
  TCopyField = procedure(const Text, What: string; Secret: boolean) of object;

  { TKindFields }

  TKindFields = class(TPanel)
  private
  type
    TFieldRow = record
      Field: TEntryField;
      Head: TLabel;
      Box: TEdit;
      Reveal: TSpeedButton;   // only for a secret
    end;
  private
    FKind: TEntryKind;
    FRows: array of TFieldRow;
    FFilling: boolean;
    FOnCopy: TCopyField;
    FOnEdited: TNotifyEvent;
    procedure AddRow(Field: TEntryField; Icons: TImageList);
    function BoxOf(Field: TEntryField): TEdit;
    procedure BoxChanged(Sender: TObject);
    procedure BoxLeft(Sender: TObject);
    procedure CopyClick(Sender: TObject);
    procedure RevealClick(Sender: TObject);
    procedure SetHidden(Row: integer; Hidden: boolean);
    procedure ShowCardSays;
  public
    constructor CreateFor(AParent: TWinControl; AKind: TEntryKind; Icons: TImageList);
    // Fills the boxes. Secrets are hidden, but for a new entry.
    procedure Load(Entry: TVaultEntry; IsNew: boolean);
    // Nothing is left on the screen or in memory.
    procedure Clear;
    // What to tell when a box has something that cannot be kept, or ''.
    function Problem: string;
    // Puts what is different into the entry. Without History the old values
    // leave no trace.
    procedure Store(Entry: TVaultEntry; History: boolean);
    // Whether it has a box for the field of this name in the file.
    function Has(const Key: string): boolean;
    // For an entry nobody gave a name.
    function NameFromBoxes: string;
    property OnCopy: TCopyField read FOnCopy write FOnCopy;
    property OnEdited: TNotifyEvent read FOnEdited write FOnEdited;
  end;

implementation

uses
  Graphics, Math, StrUtils, DateUtils, PayCards, KindTexts, ListStyle;

const
  KindRows: array[ekCard..ekPerson] of TEntryFields = (CardFields, PersonFields);

  { TKindFields }

constructor TKindFields.CreateFor(AParent: TWinControl; AKind: TEntryKind; Icons: TImageList);
var
  Field: TEntryField;
begin
  inherited Create(AParent);
  FKind := AKind;
  BevelOuter := bvNone;
  Caption := '';
  Align := alTop;
  Visible := False;
  for Field in KindRows[AKind] do
    AddRow(Field, Icons);
  Parent := AParent;
end;

procedure TKindFields.AddRow(Field: TEntryField; Icons: TImageList);
const
  RowHeight = 62;
  ButtonSize = 44;
var
  Row: TFieldRow;
  Panel, Buttons: TPanel;

  function AddButton(Image: integer; const AHint: string; Click: TNotifyEvent): TSpeedButton;
  begin
    Result := TSpeedButton.Create(Self);
    Result.Align := alRight;
    Result.Width := ButtonSize;
    Result.Flat := True;
    Result.Images := Icons;
    Result.ImageIndex := Image;
    Result.Hint := AHint;
    Result.ShowHint := True;
    Result.Tag := Length(FRows);
    Result.OnClick := Click;
    Result.Parent := Buttons;
    Buttons.Width := Buttons.Width + ButtonSize;
  end;

begin
  Row.Field := Field;
  Panel := TPanel.Create(Self);
  Panel.BevelOuter := bvNone;
  Panel.SetBounds(0, Length(FRows) * RowHeight, Width, RowHeight);
  Panel.Align := alTop;

  Row.Head := TLabel.Create(Self);
  Row.Head.Align := alTop;
  Row.Head.Caption := FieldNames[Field];
  Row.Head.Font.Color := clGrayText;
  Row.Head.ShowAccelChar := False;
  Row.Head.Parent := Panel;

  Buttons := TPanel.Create(Self);
  Buttons.BevelOuter := bvNone;
  Buttons.Width := 0;
  Buttons.Align := alRight;
  Row.Reveal := nil;
  if Field in SecretFields then
    Row.Reveal := AddButton(icReveal, 'Show or hide it', @RevealClick);
  AddButton(icCopy, 'Copy', @CopyClick);
  Buttons.Parent := Panel;

  Row.Box := TEdit.Create(Self);
  Row.Box.Align := alClient;
  Row.Box.BorderSpacing.Right := 4;
  Row.Box.BorderSpacing.Bottom := 4;
  Row.Box.Tag := Length(FRows);
  case Field of
    efExpiry: Row.Box.TextHint := 'MM/YY';
    efBirthday: Row.Box.TextHint := IfThen(DayComesFirst, '31.12.1980', '12/31/1980');
  end;
  Row.Box.OnChange := @BoxChanged;
  Row.Box.OnExit := @BoxLeft;
  Row.Box.Parent := Panel;

  Panel.Parent := Self;
  Insert(Row, FRows, Length(FRows));
  Height := Length(FRows) * RowHeight;
end;

function TKindFields.BoxOf(Field: TEntryField): TEdit;
var
  Row: TFieldRow;
begin
  Result := nil;
  for Row in FRows do
    if Row.Field = Field then
      Result := Row.Box;
end;

procedure TKindFields.SetHidden(Row: integer; Hidden: boolean);
begin
  if FRows[Row].Reveal = nil then
    Exit;
  if Hidden then
    FRows[Row].Box.PasswordChar := '*'
  else
    FRows[Row].Box.PasswordChar := #0;
  FRows[Row].Reveal.ImageIndex := IfThen(Hidden, icReveal, icHide);
end;

procedure TKindFields.Load(Entry: TVaultEntry; IsNew: boolean);
var
  I: integer;
begin
  FFilling := True;
  try
    for I := 0 to High(FRows) do
    begin
      SetHidden(I, not IsNew);
      FRows[I].Box.Text := ShownValue(FRows[I].Field, Entry[FRows[I].Field]);
    end;
  finally
    FFilling := False;
  end;
  ShowCardSays;
end;

procedure TKindFields.Clear;
var
  Row: TFieldRow;
begin
  FFilling := True;
  try
    for Row in FRows do
      Row.Box.Text := '';
  finally
    FFilling := False;
  end;
  ShowCardSays;
end;

// The brand beside the heading, and a word when the number or the date looks
// wrong. A number that fails the check can still be kept.
procedure TKindFields.ShowCardSays;
var
  Row: TFieldRow;
  Says, Digits: string;
begin
  if FKind <> ekCard then
    Exit;
  for Row in FRows do
  begin
    Says := FieldNames[Row.Field];
    case Row.Field of
      efCardNumber:
      begin
        Digits := CardDigits(Row.Box.Text);
        if CardBrand(Digits) <> '' then
          Says := Says + ', ' + CardBrand(Digits);
        if (Digits <> '') and not Row.Box.Focused and not CardNumberFits(Digits) then
          Says := Says + '. Is it complete? A digit looks wrong.';
      end;
      efExpiry: if CardExpired(KeptValue(efExpiry, Row.Box.Text), Now) then
          Says := Says + ' (expired)';
    end;
    Row.Head.Caption := Says;
  end;
end;

procedure TKindFields.BoxChanged(Sender: TObject);
begin
  if FFilling then
    Exit;
  ShowCardSays;
  if Assigned(FOnEdited) then
    FOnEdited(Self);
end;

// Written as on the card once it is complete, not under the typing hands.
procedure TKindFields.BoxLeft(Sender: TObject);
var
  Row: TFieldRow;
begin
  Row := FRows[(Sender as TComponent).Tag];
  FFilling := True;
  try
    Row.Box.Text := ShownValue(Row.Field, KeptValue(Row.Field, Row.Box.Text));
  finally
    FFilling := False;
  end;
  ShowCardSays;
end;

procedure TKindFields.CopyClick(Sender: TObject);
var
  Row: TFieldRow;
begin
  Row := FRows[(Sender as TComponent).Tag];
  // a number without its gaps, as many pages refuse those
  if Row.Field = efCardNumber then
    FOnCopy(CardDigits(Row.Box.Text), FieldNames[Row.Field], True)
  else
    FOnCopy(Row.Box.Text, FieldNames[Row.Field], Row.Field in SecretFields);
end;

procedure TKindFields.RevealClick(Sender: TObject);
var
  I: integer;
begin
  I := (Sender as TComponent).Tag;
  SetHidden(I, FRows[I].Box.PasswordChar = #0);
end;

function TKindFields.Problem: string;
var
  Typed: string;
  Year, Month: integer;
begin
  Result := '';
  if FKind = ekCard then
  begin
    Typed := Trim(BoxOf(efExpiry).Text);
    if (Typed <> '') and not ReadExpiry(Typed, Year, Month) then
      Result := 'The date of the card cannot be read. Write it as 04/31.';
  end
  else
  begin
    Typed := Trim(BoxOf(efBirthday).Text);
    if (Typed <> '') and (ReadBirthday(Typed, DayComesFirst) = '') then
      Result := 'The birthday cannot be read. Write it as ' + BoxOf(efBirthday).TextHint + '.';
  end;
end;

procedure TKindFields.Store(Entry: TVaultEntry; History: boolean);
var
  Row: TFieldRow;
begin
  for Row in FRows do
    // what still looks as it came is left as it is
    if Row.Box.Text <> ShownValue(Row.Field, Entry[Row.Field]) then
      if History then
        Entry.Change(Row.Field, KeptValue(Row.Field, Row.Box.Text))
      else
        Entry.Fill(Row.Field, KeptValue(Row.Field, Row.Box.Text));
end;

function TKindFields.Has(const Key: string): boolean;
begin
  Result := BoxOf(FieldNamed(Key)) <> nil;
end;

function TKindFields.NameFromBoxes: string;
var
  Last: string;
begin
  if FKind = ekCard then
  begin
    Last := CardDigits(BoxOf(efCardNumber).Text);
    Result := CardBrand(Last);
    if Result = '' then
      Result := 'Bank card';
    if Length(Last) >= 8 then
      Result := Result + ' ' + RightStr(Last, 4);
  end
  else
    Result := Trim(DelSpace1(BoxOf(efFirstName).Text + ' ' + BoxOf(efLastName).Text));
  if Result = '' then
    Result := 'Person';
end;

end.
