unit AppServer;

{$mode ObjFPC}{$H+}

// Hands the phone app to the phone over the local network, for as long as the
// window with the QR code is open. It serves one page and one file, under an
// address nobody can guess.

interface

uses
  Classes, SysUtils, fphttpserver, httpdefs;

const
  // the same each time, so that a firewall can let it through for good
  UsualPort = 28461;

type

  { TAppServer }

  TAppServer = class(TThread)
  private
    FServer: TFPHttpServer;
    FFile: string;
    FSecret, FAddress: string;
    FSent: boolean;
    FPort: integer;
    procedure Answer(Sender: TObject; var ARequest: TFPHTTPConnectionRequest; var AResponse: TFPHTTPConnectionResponse);
  protected
    procedure Execute; override;
  public
    constructor Create(const AppFile: string);
    destructor Destroy; override;
    // For the QR code; empty without a network.
    property Address: string read FAddress;
    property Port: integer read FPort;
    // The phone has fetched the file.
    property Sent: boolean read FSent;
  end;

implementation

uses
  Sockets, VaultCrypt;

const
  Page = '<!DOCTYPE html><html><head><meta charset="utf-8"><meta name="viewport" content="width=device-width">' +
    '<title>Agneta</title><style>body{font:18px sans-serif;text-align:center;padding:2em 1em;max-width:26em;margin:auto}' +
    'a{display:block;background:#a04a5a;color:#fff;padding:1em;border-radius:.6em;text-decoration:none;font-weight:bold;margin:1.5em 0}</style></head>' +
    '<body><h1>Agneta</h1><p>The app that unlocks Agneta on your computer with your fingerprint or face.</p><a href="%s/agneta.apk">Download</a>' +
    '<p>Open the file when it is there. Android asks once whether this browser may install apps; you can take that back afterwards.</p></body></html>';

// The address other devices reach this computer at. Nothing is sent: the
// system only says which way it would go.
function LocalAddress: string;
var
  Socket: longint;
  Target: TInetSockAddr;
  Size: TSockLen;
begin
  Result := '';
  Socket := fpSocket(AF_INET, SOCK_DGRAM, 0);
  if Socket < 0 then
    Exit;
  Target := Default(TInetSockAddr);
  Target.sin_family := AF_INET;
  Target.sin_port := htons(9);
  Target.sin_addr := StrToNetAddr('192.0.2.1');
  Size := SizeOf(Target);
  if (fpConnect(Socket, @Target, Size) = 0) and (fpGetSockName(Socket, @Target, @Size) = 0) then
    Result := NetAddrToStr(Target.sin_addr);
  CloseSocket(Socket);
end;

function IsFree(Port: word): boolean;
var
  Socket, Yes: longint;
  Place: TInetSockAddr;
begin
  Socket := fpSocket(AF_INET, SOCK_STREAM, 0);
  if Socket < 0 then
    Exit(False);
  Yes := 1;
  fpSetSockOpt(Socket, SOL_SOCKET, SO_REUSEADDR, @Yes, SizeOf(Yes));
  Place := Default(TInetSockAddr);
  Place.sin_family := AF_INET;
  Place.sin_port := htons(Port);
  Result := fpBind(Socket, @Place, SizeOf(Place)) = 0;
  CloseSocket(Socket);
end;

constructor TAppServer.Create(const AppFile: string);
var
  Local: string;
begin
  FFile := AppFile;
  FSecret := '/' + Copy(RandomID, 1, 12);
  FServer := TFPHttpServer.Create(nil);
  FPort := UsualPort;
  if not IsFree(FPort) then
    FPort := 20000 + (RandomBytes(1)[0] * 256 + RandomBytes(1)[0]) mod 20000;
  FServer.Port := FPort;
  FServer.Threaded := True;
  FServer.AcceptIdleTimeout := 200;
  FServer.OnRequest := @Answer;
  Local := LocalAddress;
  if Local <> '' then
    FAddress := Format('http://%s:%d%s', [Local, FPort, FSecret]);
  inherited Create(False);
end;

destructor TAppServer.Destroy;
begin
  FServer.Active := False;
  inherited Destroy;
  FServer.Free;
end;

procedure TAppServer.Execute;
begin
  try
    FServer.Active := True;
  except
    // the window goes on without it; the phone then finds nothing
    on Exception do FAddress := '';
  end;
end;

procedure TAppServer.Answer(Sender: TObject; var ARequest: TFPHTTPConnectionRequest; var AResponse: TFPHTTPConnectionResponse);
begin
  AResponse.SetCustomHeader('Cache-Control', 'no-store');
  if ARequest.PathInfo = FSecret then
  begin
    AResponse.ContentType := 'text/html; charset=utf-8';
    AResponse.Content := Format(Page, [FSecret]);
  end
  else if ARequest.PathInfo = FSecret + '/agneta.apk' then
  begin
    AResponse.ContentType := 'application/vnd.android.package-archive';
    AResponse.SetCustomHeader('Content-Disposition', 'attachment; filename="agneta.apk"');
    AResponse.ContentStream := TFileStream.Create(FFile, fmOpenRead or fmShareDenyWrite);
    AResponse.FreeContentStream := True;
    AResponse.SendContent;
    FSent := True;
  end
  else
  begin
    AResponse.Code := 404;
    AResponse.Content := '';
  end;
end;

end.
