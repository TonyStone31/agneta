unit frmaboutu;

{$mode objfpc}{$H+}

interface

uses
  Classes, LCLType, Forms, ExtCtrls, StdCtrls, InkPage;

type

  { TfrmAbout }

  TfrmAbout = class(TForm)
    imgApp: TImage;
    lblAuthor: TLabel;
    lblName: TLabel;
    pgLicense: TInkPage;
    procedure FormCreate(Sender: TObject);
  end;

var
  frmAbout: TfrmAbout;

// Agneta with its version.
function ProgramText: string;

implementation

{$R *.lfm}

uses
  SysUtils, FileInfo;

function ProgramText: string;
var
  Version: TProgramVersion;
begin
  Result := 'Agneta';
  if GetProgramVersion(Version) then
    Result := Format('Agneta %d.%d.%d', [Version.Major, Version.Minor, Version.Revision]);
end;

const
  License = 'BSD Zero Clause License (0BSD)' + LineEnding + LineEnding +
    'Permission to use, copy, modify, and/or distribute this software for any purpose with or without fee is hereby granted.' + LineEnding +
    LineEnding + 'THE SOFTWARE IS PROVIDED "AS IS" AND THE AUTHOR DISCLAIMS ALL WARRANTIES WITH REGARD TO THIS SOFTWARE INCLUDING ALL IMPLIED WARRANTIES OF ' +
    'MERCHANTABILITY AND FITNESS. IN NO EVENT SHALL THE AUTHOR BE LIABLE FOR ANY SPECIAL, DIRECT, INDIRECT, OR CONSEQUENTIAL DAMAGES OR ANY DAMAGES ' +
    'WHATSOEVER RESULTING FROM LOSS OF USE, DATA OR PROFITS, WHETHER IN AN ACTION OF CONTRACT, NEGLIGENCE OR OTHER TORTIOUS ACTION, ARISING OUT OF ' +
    'ANY CONNECTION WITH THE USE OR PERFORMANCE OF THIS SOFTWARE.' + LineEnding + LineEnding +
    'Built with Free Pascal and Lazarus. Encryption by CryptoLib4Pascal and its libraries, under the MIT license.';

// Plain text as paragraphs: an empty line parts them.
function AsHtml(const Text: string): string;
var
  Lines: TStringList;
  Line, Part: string;
begin
  Result := '';
  Part := '';
  Lines := TStringList.Create;
  try
    Lines.Text := Text;
    Lines.Add('');
    for Line in Lines do
      if Trim(Line) = '' then
      begin
        if Part <> '' then
          Result := Result + '<p>' + Part + '</p>';
        Part := '';
      end
      else
      begin
        if Part <> '' then
          Part := Part + '<br>';
        Part := Part + StringReplace(StringReplace(StringReplace(Line, '&', '&amp;', [rfReplaceAll]), '<', '&lt;', [rfReplaceAll]), '>', '&gt;', [rfReplaceAll]);
      end;
  finally
    Lines.Free;
  end;
end;

procedure TfrmAbout.FormCreate(Sender: TObject);
var
  Notice: TResourceStream;
  Shown: string;
  Lines: TStringList;
begin
  lblName.Caption := ProgramText;
  imgApp.Picture.LoadFromResourceName(HINSTANCE, 'UI_APP');
  Shown := License;
  if FindResource(HINSTANCE, 'APPLE_LICENSE', RT_RCDATA) <> 0 then
  begin
    Notice := TResourceStream.Create(HINSTANCE, 'APPLE_LICENSE', RT_RCDATA);
    Lines := TStringList.Create;
    try
      Lines.LoadFromStream(Notice);
      Shown := Shown + LineEnding + LineEnding + 'The list of pages for changing a password is from password-manager-resources:' + LineEnding + LineEnding + Lines.Text;
    finally
      Lines.Free;
      Notice.Free;
    end;
  end;
  pgLicense.LoadHTML(AsHtml(Shown));
end;

end.
