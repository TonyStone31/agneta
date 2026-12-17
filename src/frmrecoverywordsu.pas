unit frmRecoveryWordsU;

{$mode ObjFPC}{$H+}

// The windows for recovery words: showing new ones to write down, with a
// check that they were, and typing them in to open the vault.

interface

uses
  Classes, SysUtils;

type
  // False, with a message, keeps the window open for another try.
  TWordsCheck = function(const Text: string; out AMessage: string): boolean of object;

// Shows the words, then asks for three of them. True when they were right.
function ShowNewWords(const Words: TStringArray): boolean;
function AskForWords(OnCheck: TWordsCheck): boolean;

implementation

uses
  LCLType, Forms, Controls, Graphics, StdCtrls, ExtCtrls, RecoveryWords;

const
  FixedFont = {$IFDEF WINDOWS}'Consolas'{$ELSE}{$IFDEF DARWIN}'Menlo'{$ELSE}'Monospace'{$ENDIF}{$ENDIF};

type
  TWordsWindow = class(TForm)
  private
    FWords: TStringArray;
    FAsked: array[0..2] of integer;
    FTitle, FText, FProblem: TLabel;
    FGrid: TPanel;
    FAnswers: array[0..2] of TEdit;
    FAnswerPanel: TPanel;
    FButtons: TPanel;
    FNext, FBack: TButton;
    FTyped: TMemo;
    FOnCheck: TWordsCheck;
    FPlaced: integer;
    function NextTop: integer;
    function MakeLabel(AParent: TWinControl; const ACaption: string; Big: boolean = False): TLabel;
    function MakeButton(const ACaption: string; AOnClick: TNotifyEvent): TButton;
    procedure ShowWords;
    procedure ShowCheck;
    procedure NextClick(Sender: TObject);
    procedure BackClick(Sender: TObject);
    procedure CheckWordsClick(Sender: TObject);
    procedure OpenClick(Sender: TObject);
    procedure KeyDownHere(Sender: TObject; var Key: word; Shift: TShiftState);
  public
    constructor CreateFor(const Words: TStringArray);
    constructor CreateAsking(OnCheck: TWordsCheck);
  end;

// Below everything placed before: alTop controls go in the order of their Top.
function TWordsWindow.NextTop: integer;
begin
  Inc(FPlaced);
  Result := 10000 + FPlaced;
end;

function TWordsWindow.MakeLabel(AParent: TWinControl; const ACaption: string; Big: boolean): TLabel;
begin
  Result := TLabel.Create(Self);
  Result.Parent := AParent;
  Result.Align := alTop;
  Result.WordWrap := True;
  Result.AutoSize := True;
  Result.ShowAccelChar := False;
  Result.BorderSpacing.Left := Scale96ToForm(16);
  Result.BorderSpacing.Right := Scale96ToForm(16);
  Result.BorderSpacing.Top := Scale96ToForm(10);
  Result.Caption := ACaption;
  if Big then
  begin
    Result.Font.Height := -Scale96ToForm(19);
    Result.Font.Style := [fsBold];
  end;
  Result.Top := NextTop;
end;

function TWordsWindow.MakeButton(const ACaption: string; AOnClick: TNotifyEvent): TButton;
begin
  Result := TButton.Create(Self);
  Result.Parent := FButtons;
  Result.Align := alRight;
  Result.AutoSize := True;
  Result.Constraints.MinWidth := Scale96ToForm(100);
  Result.Constraints.MinHeight := Scale96ToForm(32);
  Result.BorderSpacing.Around := Scale96ToForm(8);
  Result.Caption := ACaption;
  Result.OnClick := AOnClick;
end;

procedure Setup(Form: TWordsWindow);
begin
  with Form do
  begin
    BorderStyle := bsDialog;
    BorderIcons := [biSystemMenu];
    Position := poMainFormCenter;
    KeyPreview := True;
    OnKeyDown := @KeyDownHere;
    Width := Scale96ToForm(480);
    AutoSize := True;
    FButtons := TPanel.Create(Form);
    FButtons.Parent := Form;
    // last of the stack; an AutoSize form leaves no room for alBottom
    FButtons.Align := alTop;
    FButtons.Top := 20000;
    FButtons.BevelOuter := bvNone;
    FButtons.AutoSize := True;
    FButtons.BorderSpacing.Top := Scale96ToForm(12);
  end;
end;

constructor TWordsWindow.CreateFor(const Words: TStringArray);
var
  I, Row: integer;
  L: TLabel;
  Cell: TPanel;
begin
  inherited CreateNew(nil);
  Setup(Self);
  Caption := 'Recovery words';
  FWords := Words;
  FTitle := MakeLabel(Self, 'Write these words on paper', True);
  FText := MakeLabel(Self, 'In this order, by hand. Not in a file, not in a photo, not in another program. ' + 'Agneta shows them only now and does not keep them.');
  FGrid := TPanel.Create(Self);
  FGrid.Parent := Self;
  FGrid.Align := alTop;
  FGrid.Top := NextTop;
  FGrid.BevelOuter := bvNone;
  FGrid.BorderSpacing.Around := Scale96ToForm(16);
  FGrid.ChildSizing.ControlsPerLine := 3;
  FGrid.ChildSizing.Layout := cclLeftToRightThenTopToBottom;
  FGrid.ChildSizing.EnlargeHorizontal := crsHomogenousChildResize;
  FGrid.ChildSizing.HorizontalSpacing := Scale96ToForm(12);
  FGrid.ChildSizing.VerticalSpacing := Scale96ToForm(4);
  FGrid.AutoSize := True;
  // down each column, as people write them
  for Row := 0 to 7 do
    for I := 0 to 2 do
    begin
      Cell := TPanel.Create(Self);
      Cell.BevelOuter := bvNone;
      Cell.AutoSize := True;
      Cell.Parent := FGrid;
      L := TLabel.Create(Self);
      L.Parent := Cell;
      L.Font.Name := FixedFont;
      L.Font.Height := -Scale96ToForm(17);
      L.Font.Style := [fsBold];
      L.Caption := Format('%2d. %s', [I * 8 + Row + 1, FWords[I * 8 + Row]]);
    end;
  FAnswerPanel := TPanel.Create(Self);
  FAnswerPanel.Parent := Self;
  FAnswerPanel.Align := alTop;
  FAnswerPanel.Top := NextTop;
  FAnswerPanel.BevelOuter := bvNone;
  FAnswerPanel.AutoSize := True;
  FAnswerPanel.Visible := False;
  for I := 0 to 2 do
  begin
    FAnswers[I] := TEdit.Create(Self);
    FAnswers[I].Parent := FAnswerPanel;
    FAnswers[I].Align := alTop;
    FAnswers[I].Top := I * 100;
    FAnswers[I].BorderSpacing.Left := Scale96ToForm(16);
    FAnswers[I].BorderSpacing.Right := Scale96ToForm(16);
    FAnswers[I].BorderSpacing.Top := Scale96ToForm(8);
  end;
  FProblem := MakeLabel(Self, '');
  FProblem.Font.Color := clRed;
  FNext := MakeButton('I wrote them down', @NextClick);
  FNext.Default := True;
  FBack := MakeButton('See the words again', @BackClick);
  FBack.Visible := False;
  MakeButton('Cancel', nil).ModalResult := mrCancel;
end;

constructor TWordsWindow.CreateAsking(OnCheck: TWordsCheck);
begin
  inherited CreateNew(nil);
  Setup(Self);
  Caption := 'Recovery words';
  FOnCheck := OnCheck;
  MakeLabel(Self, 'Open the vault with the recovery words', True);
  MakeLabel(Self, 'Type the 24 words from your paper, in order. The first four letters of each are enough. ' + 'Then you choose a new master password.');
  FTyped := TMemo.Create(Self);
  FTyped.Parent := Self;
  FTyped.Align := alTop;
  FTyped.Top := NextTop;
  FTyped.Height := Scale96ToForm(120);
  FTyped.WordWrap := True;
  FTyped.ScrollBars := ssAutoVertical;
  FTyped.BorderSpacing.Around := Scale96ToForm(16);
  FProblem := MakeLabel(Self, '');
  FProblem.Font.Color := clRed;
  // not the default button: Enter makes a new line in the box
  MakeButton('Open', @OpenClick);
  MakeButton('Cancel', nil).ModalResult := mrCancel;
  ActiveControl := FTyped;
end;

procedure TWordsWindow.ShowWords;
begin
  FTitle.Caption := 'Write these words on paper';
  FText.Caption := 'In this order, by hand. Not in a file, not in a photo, not in another program. ' + 'Agneta shows them only now and does not keep them.';
  // in the place of the other, above the buttons
  FGrid.Top := FAnswerPanel.Top;
  FAnswerPanel.Visible := False;
  FGrid.Visible := True;
  FBack.Visible := False;
  FProblem.Caption := '';
  FNext.Caption := 'I wrote them down';
  FNext.OnClick := @NextClick;
end;

procedure TWordsWindow.ShowCheck;
var
  I, J, K: integer;
  Taken: boolean;
begin
  // three different places, in order
  for I := 0 to 2 do
    repeat
      FAsked[I] := Random(RecoveryWordCount);
      Taken := False;
      for J := 0 to I - 1 do
        Taken := Taken or (FAsked[J] = FAsked[I]);
    until not Taken;
  for I := 0 to 1 do
    for J := I + 1 to 2 do
      if FAsked[J] < FAsked[I] then
      begin
        K := FAsked[I];
        FAsked[I] := FAsked[J];
        FAsked[J] := K;
      end;
  FTitle.Caption := 'Check the paper';
  FText.Caption := 'Type these words from what you wrote, not from memory.';
  for I := 0 to 2 do
  begin
    FAnswers[I].Text := '';
    FAnswers[I].TextHint := Format('Word %d', [FAsked[I] + 1]);
  end;
  FAnswerPanel.Top := FGrid.Top;
  FGrid.Visible := False;
  FAnswerPanel.Visible := True;
  FBack.Visible := True;
  FProblem.Caption := '';
  FNext.Caption := 'Check';
  FNext.OnClick := @CheckWordsClick;
  ActiveControl := FAnswers[0];
end;

procedure TWordsWindow.NextClick(Sender: TObject);
begin
  ShowCheck;
end;

procedure TWordsWindow.BackClick(Sender: TObject);
begin
  ShowWords;
end;

procedure TWordsWindow.CheckWordsClick(Sender: TObject);
var
  I: integer;
begin
  for I := 0 to 2 do
    if CompleteWord(FAnswers[I].Text) <> FWords[FAsked[I]] then
    begin
      FProblem.Caption := Format('Word %d is not right. Look at the paper again, or see the words again.', [FAsked[I] + 1]);
      FAnswers[I].SetFocus;
      FAnswers[I].SelectAll;
      Exit;
    end;
  ModalResult := mrOk;
end;

procedure TWordsWindow.OpenClick(Sender: TObject);
var
  Msg: string;
begin
  Screen.Cursor := crHourGlass;
  try
    if FOnCheck(FTyped.Text, Msg) then
    begin
      ModalResult := mrOk;
      Exit;
    end;
  finally
    Screen.Cursor := crDefault;
  end;
  FProblem.Caption := Msg;
  FTyped.SetFocus;
end;

procedure TWordsWindow.KeyDownHere(Sender: TObject; var Key: word; Shift: TShiftState);
begin
  if Key = VK_ESCAPE then
  begin
    Key := 0;
    ModalResult := mrCancel;
  end;
end;

procedure Wipe(Memo: TMemo);
begin
  if Memo <> nil then
    Memo.Text := StringOfChar(' ', Length(Memo.Text));
end;

function ShowNewWords(const Words: TStringArray): boolean;
var
  W: TWordsWindow;
begin
  W := TWordsWindow.CreateFor(Words);
  try
    Result := W.ShowModal = mrOk;
  finally
    W.Free;
  end;
end;

function AskForWords(OnCheck: TWordsCheck): boolean;
var
  W: TWordsWindow;
begin
  W := TWordsWindow.CreateAsking(OnCheck);
  try
    Result := W.ShowModal = mrOk;
    Wipe(W.FTyped);
  finally
    W.Free;
  end;
end;

initialization
  Randomize;

end.
