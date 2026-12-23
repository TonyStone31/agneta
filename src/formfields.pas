unit FormFields;

{$mode ObjFPC}{$H+}

// Payment cards and addresses on web pages: which box wants what, and the text
// for it from an entry of the vault. Rules only. What a page says about its
// boxes comes from loginwatch, or from the phone.

interface

uses
  Types, VaultStore;

const
  // Forms are read and offered only when this is True. Logins do not need it.
  OffersForms = False;

type
  TBoxKind = (bkText, bkPassword, bkChoice, bkOther);

  // What a page tells about one box. Anything may be missing.
  TFormBox = record
    Kind: TBoxKind;
    Name: string;            // its label
    Hint: string;            // what stands in it while it is empty, and its description
    HtmlID, HtmlName: string;
    InputType: string;       // text, email, tel, search, date...
    AutoComplete: string;    // the attribute of the page
    MaxLength: integer;      // 0 when not known
    Choices: array of string;// of a drop-down, in its order
    Form: integer;           // boxes of one form have the same number
    Frame: integer;          // 0 for the page itself
    URL: string;             // of the page or frame it is on
    TopURL: string;          // of the page in the tab
    Hidden: boolean;         // the user cannot see it
    ReadOnly: boolean;
    Filled: boolean;         // something was typed or chosen
  end;
  TFormBoxes = array of TFormBox;

  TFormField = (ffNone,
    ffCardNumber, ffCardHolder, ffCardFirstName, ffCardLastName, ffExpiry, ffExpiryMonth, ffExpiryYear, ffCardCode,
    ffFullName, ffFirstName, ffMiddleName, ffLastName, ffCompany, ffEmail,
    // the number without the country, the digits after the area, and those in two parts
    ffPhone, ffPhoneCountry, ffPhoneNational, ffPhoneArea, ffPhoneLocal, ffPhonePrefix, ffPhoneSuffix,
    ffStreet, ffStreet2, ffHouseNumber, ffCity, ffRegion, ffPostCode, ffCountry,
    ffBirthday, ffBirthDayOfMonth, ffBirthMonth, ffBirthYear);
  TFormFieldSet = set of TFormField;

  TFormMeaning = record
    Field: TFormField;
    Part: integer;      // 1 to 4 when the card number goes into four boxes, else 0
    Sure: boolean;      // False when the page says different things about the box
    Section: integer;   // a second address in the same form has another number
  end;
  TFormMeanings = array of TFormMeaning;

  TSkipReason = (srNone,
    srHidden,           // the user cannot see it
    srNotEncrypted,     // a card, and no https all the way
    srOtherSite,        // in a frame of a site the user was not shown
    srUnsure,
    srNotEmpty,
    srNoValue,          // the entry has nothing that fits
    srReadOnly,
    srGone,             // the page or the window changed meanwhile
    srFailed);          // the box did not take it

  // One box of a form, and what is to be done with it.
  TFillStep = record
    Box: integer;       // its place in the list
    Field: TFormField;
    Text: string;       // what goes in; for a drop-down the choice as it is written there
    Choice: integer;    // its place among the choices, or -1
    Skip: TSkipReason;  // srNone when it is to be filled
  end;
  TFillSteps = array of TFillStep;

  TFillOptions = record
    Overwrite: boolean;          // also boxes that have something in them
    Hosts: array of string;      // sites the user was shown, besides the one of the box
  end;

const
  CardBoxes = [ffCardNumber..ffCardCode];
  PersonBoxes = [ffFullName..ffBirthYear];
  SecretBoxes = [ffCardNumber, ffCardCode];

  BoxNames: array[TFormField] of string = ('', 'card number', 'name on card', 'first name on card', 'last name on card', 'expiry', 'expiry month',
    'expiry year', 'security code', 'name', 'first name', 'middle name', 'last name', 'company', 'e-mail', 'phone', 'country code of the phone',
    'phone', 'area code', 'phone', 'phone', 'phone', 'street', 'second address line', 'house number', 'city', 'state', 'postal code', 'country',
    'birthday', 'day of birth', 'month of birth', 'year of birth');

  SkipTexts: array[TSkipReason] of string = ('', 'cannot be seen', 'the page is not encrypted', 'belongs to another site', 'not sure what it is for',
    'has something in it', 'nothing that fits', 'cannot be changed', 'the page changed', 'did not take it');

// What each box is for, judged together with the ones around it.
function ReadForm(const Boxes: TFormBoxes): TFormMeanings;

// What one box may be for by itself, and quickly. ffNone means that reading the
// whole form is not worth it; anything else is only a guess.
function MayBeFormBox(const Box: TFormBox): boolean;

// Whether an entry should be offered at the box with the focus, and of which
// kind. A lone e-mail box is no reason to.
function FormKindAt(const Boxes: TFormBoxes; const Meanings: TFormMeanings; Here: integer; out Kind: TEntryKind): boolean;

// The text for a box, or '' when nothing fits.
function TextFor(const Boxes: TFormBoxes; const Meanings: TFormMeanings; Index: integer; Entry: TVaultEntry): string;

// The boxes that belong with the one the user is in, with what goes into each
// or why it stays as it is. Nothing is filled that is not in here.
function PlanFill(const Boxes: TFormBoxes; const Meanings: TFormMeanings; Here: integer; Entry: TVaultEntry; const Options: TFillOptions): TFillSteps;

// Sites of frames that have boxes for this kind of entry, besides the one the
// user is in: to be shown before they are passed as Options.Hosts.
function OtherHosts(const Boxes: TFormBoxes; const Meanings: TFormMeanings; Here: integer; Kind: TEntryKind): TStringDynArray;

// False for a place no user can see however far the page is scrolled.
function CanBeSeen(const Place, Page: TRect): boolean;
// Whether it can be seen right now.
function InSight(const Place, Page: TRect): boolean;
// The place a program reports for a box. Empty when it makes no sense: one that
// is not on the screen may be said to be at the lowest number there is.
function ReportedPlace(X, Y, W, H: double): TRect;

// How many characters, not bytes.
function CharsIn(const S: string): integer;

// The parts of a name, and back. A single word has no parts.
procedure SplitName(const Full: string; out First, Middle, Last: string);
function JoinName(const First, Middle, Last: string): string;

// The number without the country and the digits of the country, both '' when
// they cannot be told. Trunk is the 0 that goes before it inside the country.
procedure SplitPhone(const Phone, Country: string; out CountryDigits, National, Trunk: string);

implementation

uses
  SysUtils, StrUtils, Math, SiteMatch;

type
  // what is only known together with the boxes around it
  TWeak = (wkNone, wkName, wkCode, wkDay, wkMonth, wkYear, wkDayOrYear, wkCounty);

  TGuess = record
    Field: TFormField;
    Weak: TWeak;
    Doubt: boolean;     // another of its names says something else
    Told: boolean;      // by the page's autocomplete
    Section: string;
  end;
  TGuesses = array of TGuess;

  TWords = array of string;

const
  // boxes that are for none of it, whatever else they say
  Never: TWords = ('search', 'suche', 'suchen', 'suchbegriff', 'buscar', 'busqueda', 'recherche', 'rechercher', 'captcha',
    'order number', 'order no', 'bestellnummer', 'auftragsnummer', 'numero de commande', 'numero de pedido', 'tracking', 'sendungsnummer', 'invoice',
    'rechnungsnummer', 'reference', 'iban', 'bic', 'swift', 'routing', 'account number', 'account name', 'kontonummer', 'passport', 'reisepass', 'pasaporte',
    'passeport', 'driver', 'vat', 'ust', 'tax', 'siret', 'nif', 'ssn', 'social security', 'customer number', 'kundennummer', 'insurance', 'message', 'comment',
    'comments', 'nachricht', 'subject', 'betreff', 'url', 'website', 'web address', 'webseite', 'domain', 'ip address', 'mac address', 'serial', 'username',
    'user name', 'benutzername', 'nutzername', 'nom d utilisateur', 'nombre de usuario', 'password', 'passwort', 'kennwort', 'contrasena', 'mot de passe',
    'nickname', 'display name', 'pet', 'pets', 'dog', 'cat', 'haustier', 'mother', 'mothers', 'maiden', 'emergency', 'quantity', 'qty', 'amount', 'betrag',
    'montant', 'importe', 'file name', 'project name', 'product name', 'fax', 'telefax', 'segundo apellido', 'company size', 'wallet', 'address name',
    'address type', 'phone type', 'friend', 'friends');
  // numbers that look like a card's and are none, and codes
  NoCard: TWords = ('gift', 'giftcard', 'gift card', 'geschenkkarte', 'geschenkgutschein', 'gutschein', 'gutscheinnummer', 'gutscheincode', 'cadeau', 'regalo',
    'coupon', 'voucher', 'promo', 'promocode', 'promotion', 'promotional', 'discount', 'rabatt', 'rabattcode', 'cupon', 'loyalty', 'membership', 'member',
    'library', 'rewards', 'kundenkarte', 'fidelite', 'fidelidad', 'id card', 'sim card', 'last 4', 'last four', 'letzte 4', 'store credit', 'redeem');
  SentCode: TWords = ('sent', 'send', 'sms', 'text message', 'texted', 'otp', 'one time', 'onetime', 'totp', 'authenticator', 'authentication', 'verification',
    'verify', '6 digit', 'six digit', '2 fa', 'mfa', 'two factor', 'two step', 'gesendet', 'geschickt', 'bestatigungscode', 'einmalcode', 'envoye', 'recu par',
    'enviado', 'enviamos', 'verificacion', 'login code');

  EmailWords: TWords = ('email', 'e mail', 'emailaddress', 'mail address', 'mailadresse', 'email address', 'correo', 'correo electronico', 'courriel',
    'adresse mail', 'adresse electronique', 'useremail');
  PhoneWords: TWords = ('phone', 'telephone', 'tel', 'phonenumber', 'phone number', 'telephonenumber', 'mobile', 'mobilephone', 'cell', 'cellphone', 'handy',
    'handynummer', 'telefon', 'telefonnummer', 'mobilnummer', 'mobiltelefon', 'rufnummer', 'telefono', 'movil', 'celular', 'telefone', 'numero de telephone');
  DialWords: TWords = ('country code', 'countrycode', 'country', 'dial code', 'dialcode', 'dialing code', 'calling code', 'landervorwahl', 'landesvorwahl',
    'indicatif pays', 'indicatif du pays', 'codigo de pais', 'codigo pais', 'prefijo internacional');
  AreaWords: TWords = ('area code', 'areacode', 'area', 'vorwahl', 'ortsvorwahl', 'codigo de area', 'indicatif regional');
  ExtensionWords: TWords = ('extension', 'ext', 'durchwahl');
  CompanyWords: TWords = ('company', 'company name', 'companyname', 'organization', 'organi' + 'sation', 'organizacion', 'business name', 'firma', 'firmenname',
    'unternehmen', 'entreprise', 'societe', 'raison sociale', 'empresa', 'razon social', 'compania');
  FullNames: TWords = ('full name', 'fullname', 'first and last name', 'first last name', 'name and surname', 'vollstandiger name', 'vor und nachname',
    'vorname und nachname', 'vorname nachname', 'vorname name', 'nom complet', 'nom et prenom', 'nom prenom', 'prenom et nom', 'nom et prenoms', 'nombre completo',
    'nombre y apellidos', 'nombre y apellido', 'recipient name', 'receiver name', 'name des empfangers');
  Recipients: TWords = ('recipient', 'empfanger', 'destinataire', 'destinatario');
  MiddleNames: TWords = ('middle name', 'middlename', 'middle initial', 'middle', 'zweiter vorname', 'weitere vornamen', 'second prenom', 'deuxieme prenom',
    'segundo nombre', 'additional name');
  FirstNames: TWords = ('first name', 'firstname', 'fname', 'given name', 'givenname', 'forename', 'first', 'vorname', 'prenom', 'nombre de pila', 'primer nombre');
  LastNames: TWords = ('last name', 'lastname', 'lname', 'surname', 'family name', 'familyname', 'last', 'nachname', 'familienname', 'zuname', 'nom de famille',
    'apellido', 'apellidos', 'primer apellido');
  Line2Sure: TWords = ('line 2', 'address 2', 'addr 2', 'street 2', 'strasse 2', 'adresse 2', 'direccion 2', 'address line two', 'adresszusatz', 'anschrift 2',
    'complement d adresse', 'address 2 line');
  Line3: TWords = ('line 3', 'address 3', 'addr 3', 'street 3', 'adresse 3', 'line 4', 'address 4');
  Line1: TWords = ('line 1', 'address 1', 'addr 1', 'street 1', 'street address', 'streetaddress', 'adresse 1', 'direccion 1', 'strasse 1');
  Line2Words: TWords = ('apartment', 'apt', 'suite', 'unit', 'floor', 'zusatz', 'appartement', 'complement', 'piso', 'puerta', 'wohnung', 'etage', 'batiment');
  HouseWords: TWords = ('hausnummer', 'hausnr', 'haus nr', 'house number', 'house no', 'housenumber', 'housenr', 'street number', 'streetnumber', 'numero de voie',
    'numero de rue', 'numero exterior');
  StreetName: TWords = ('strasse', 'str', 'calle', 'rue', 'voie', 'street name', 'street and', 'street house', 'address');
  StreetWords: TWords = ('address', 'street', 'addr', 'strasse', 'str', 'anschrift', 'adresse', 'rue', 'voie', 'direccion', 'calle', 'domicilio', 'streetname');
  PostWords: TWords = ('zip', 'zipcode', 'zip code', 'postal code', 'postalcode', 'postcode', 'post code', 'postal', 'plz', 'postleitzahl', 'code postal',
    'codepostal', 'codigo postal', 'codigopostal', 'cp');
  CityWords: TWords = ('city', 'town', 'locality', 'suburb', 'ort', 'stadt', 'wohnort', 'ville', 'commune', 'localite', 'ciudad', 'poblacion', 'localidad',
    'municipio');
  RegionWords: TWords = ('state', 'province', 'region', 'bundesland', 'kanton', 'canton', 'provincia', 'estado', 'departement', 'etat');
  CountryWords: TWords = ('country', 'countrycode', 'countryname', 'pays', 'pais');

  BirthWords: TWords = ('birth', 'birthday', 'birthdate', 'birthmonth', 'birthyear', 'dob', 'bday', 'geburtsdatum', 'geburtstag', 'geburtsjahr', 'geburtsmonat',
    'gebdat', 'geb', 'naissance', 'nacimiento', 'cumpleanos');
  BirthOther: TWords = ('place', 'city', 'country', 'name', 'lieu', 'lugar', 'ville', 'pays', 'pais', 'certificate');
  DayWords: TWords = ('day', 'tag', 'jour', 'dia', 'dd', 'tt');
  MonthWords: TWords = ('month', 'monat', 'mois', 'mes', 'mm', 'birthmonth', 'geburtsmonat');
  YearWords: TWords = ('year', 'jahr', 'annee', 'ano', 'yy', 'yyyy', 'jjjj', 'aaaa', 'aa', 'birthyear', 'geburtsjahr');

  CodeWords: TWords = ('cvc', 'cvv', 'cvn', 'csc', 'cvc 2', 'cvv 2', 'cvccode', 'cvvcode', 'cvcnumber', 'cvvnumber', 'cccvc', 'cccvv', 'cccsc', 'cardcvc', 'cardcvv',
    'card code', 'card security code', 'card verification', 'cardcode', 'kartenprufnummer', 'kartenprufziffer', 'prufziffer der karte', 'cryptogramme',
    'cryptogramme visuel');
  PerhapsCode: TWords = ('security code', 'securitycode', 'sicherheitscode', 'sicherheitsnummer', 'prufnummer', 'prufziffer', 'code de securite',
    'codigo de seguridad');
  HolderWords: TWords = ('name on card', 'name on the card', 'name on credit card', 'nameoncard', 'cardholder', 'card holder', 'cardholdername', 'cardholder name',
    'cc name', 'ccname', 'cardname', 'card name', 'credit card name', 'card owner', 'cc owner', 'cc holder', 'ccholder', 'holdername', 'holder name',
    'karteninhaber', 'name auf der karte', 'name des karteninhabers', 'titulaire', 'nom sur la carte', 'titular', 'nombre en la tarjeta');
  StartWords: TWords = ('start date', 'valid from', 'issue date', 'issue number', 'gultig ab', 'gultig von', 'date de debut', 'valida desde');
  ExpiryWords: TWords = ('exp', 'expiry', 'expiration', 'expires', 'expire', 'expdate', 'expirydate', 'expirationdate', 'valid thru', 'valid until', 'good thru',
    'valid to', 'gultig bis', 'ablaufdatum', 'verfallsdatum', 'verfalldatum', 'ablauf', 'caducidad', 'vencimiento', 'fin de validite', 'ccexp', 'cardexpiry',
    'ccexpiry', 'expmonth', 'expirationmonth', 'expirymonth', 'ccmonth', 'cc month', 'card month', 'ccexpmonth', 'expyear', 'expirationyear', 'expiryyear',
    'ccyear', 'cc year', 'card year', 'ccexpyear');
  ExpiryMonths: TWords = ('expmonth', 'expirationmonth', 'expirymonth', 'ccmonth', 'ccexpmonth');
  ExpiryYears: TWords = ('expyear', 'expirationyear', 'expiryyear', 'ccyear', 'ccexpyear');
  NumberWords: TWords = ('card number', 'cardnumber', 'card no', 'card num', 'cardnum', 'cardno', 'cc number', 'ccnumber', 'ccnum', 'cc num', 'cc no', 'ccno',
    'creditcardnumber', 'credit card no', 'kartennummer', 'kreditkartennummer', 'kreditkarten nr', 'numero de carte', 'numero de la carte', 'numero de tarjeta',
    'numero de la tarjeta', 'n de carte', 'pan');
  // only when nothing else is said
  NumberAlone: TWords = ('card', 'credit card', 'debit card', 'credit or debit card', 'credit debit card', 'creditcard', 'kreditkarte', 'carte bancaire',
    'carte de credit', 'tarjeta de credito', 'tarjeta', '1234 1234 1234 1234', '0000 0000 0000 0000', 'xxxx xxxx xxxx xxxx', '1234 5678 9012 3456',
    '1111 2222 3333 4444', '4242 4242 4242 4242');
  // says nothing about what the box is for
  Filler: TWords = ('required', 'optional', 'pflichtfeld', 'obligatoire', 'facultatif', 'obligatorio', 'opcional', 'erforderlich', 'your', 'ihr', 'ihre', 'votre',
    'su', 'tu', 'enter', 'please', 'bitte', 'the', 'shipping', 'billing', 'delivery', 'customer', 'contact', 'checkout', 'form', 'input', 'field', 'txt', 'r',
    'order');
  ShippingWords: TWords = ('shipping', 'shipto', 'ship to', 'delivery', 'lieferadresse', 'lieferung', 'livraison', 'envio', 'entrega');
  BillingWords: TWords = ('billing', 'billto', 'bill to', 'rechnungsadresse', 'rechnung', 'facturation', 'facturacion', 'invoice address');

type
  TToken = record
    Text: string;
    Field: TFormField;
  end;

const
  // of the autocomplete attribute; a token that is not here is for something else
  Tokens: array[0..39] of TToken = (
    (Text: 'cc-number'; Field: ffCardNumber), (Text: 'cc-name'; Field: ffCardHolder), (Text: 'cc-given-name'; Field: ffCardFirstName),
    (Text: 'cc-family-name'; Field: ffCardLastName), (Text: 'cc-exp'; Field: ffExpiry), (Text: 'cc-exp-month'; Field: ffExpiryMonth),
    (Text: 'cc-exp-year'; Field: ffExpiryYear), (Text: 'cc-csc'; Field: ffCardCode), (Text: 'name'; Field: ffFullName), (Text: 'given-name'; Field: ffFirstName),
    (Text: 'additional-name'; Field: ffMiddleName), (Text: 'family-name'; Field: ffLastName), (Text: 'organization'; Field: ffCompany),
    (Text: 'email'; Field: ffEmail), (Text: 'tel'; Field: ffPhone), (Text: 'tel-country-code'; Field: ffPhoneCountry),
    (Text: 'tel-national'; Field: ffPhoneNational), (Text: 'tel-area-code'; Field: ffPhoneArea), (Text: 'tel-local'; Field: ffPhoneLocal),
    (Text: 'tel-local-prefix'; Field: ffPhonePrefix), (Text: 'tel-local-suffix'; Field: ffPhoneSuffix), (Text: 'street-address'; Field: ffStreet),
    (Text: 'address-line1'; Field: ffStreet), (Text: 'address-line2'; Field: ffStreet2), (Text: 'address-line3'; Field: ffNone),
    (Text: 'address-level1'; Field: ffRegion), (Text: 'address-level2'; Field: ffCity), (Text: 'address-level3'; Field: ffNone),
    (Text: 'address-level4'; Field: ffNone), (Text: 'postal-code'; Field: ffPostCode), (Text: 'country'; Field: ffCountry),
    (Text: 'country-name'; Field: ffCountry), (Text: 'bday'; Field: ffBirthday), (Text: 'bday-day'; Field: ffBirthDayOfMonth),
    (Text: 'bday-month'; Field: ffBirthMonth), (Text: 'bday-year'; Field: ffBirthYear), (Text: 'cc-additional-name'; Field: ffNone),
    (Text: 'cc-type'; Field: ffNone), (Text: 'tel-extension'; Field: ffNone), (Text: 'one-time-code'; Field: ffNone));

  MonthNames: array[1..12] of array[0..3] of string = (('january', 'januar', 'janvier', 'enero'), ('february', 'februar', 'fevrier', 'febrero'),
    ('march', 'marz', 'mars', 'marzo'), ('april', 'april', 'avril', 'abril'), ('may', 'mai', 'mai', 'mayo'), ('june', 'juni', 'juin', 'junio'),
    ('july', 'juli', 'juillet', 'julio'), ('august', 'august', 'aout', 'agosto'), ('september', 'september', 'septembre', 'septiembre'),
    ('october', 'oktober', 'octobre', 'octubre'), ('november', 'november', 'novembre', 'noviembre'), ('december', 'dezember', 'decembre', 'diciembre'));

type
  TRegion = record
    Code, Name: string;
  end;

  TCountry = record
    Code, Dial, Trunk: string;
    Names: string;   // separated by |, the English one first
  end;

const
  // states of the US with its territories, and provinces of Canada
  Regions: array[0..68] of TRegion = (
    (Code: 'AL'; Name: 'Alabama'), (Code: 'AK'; Name: 'Alaska'), (Code: 'AZ'; Name: 'Arizona'), (Code: 'AR'; Name: 'Arkansas'), (Code: 'CA'; Name: 'California'),
    (Code: 'CO'; Name: 'Colorado'), (Code: 'CT'; Name: 'Connecticut'), (Code: 'DE'; Name: 'Delaware'), (Code: 'DC'; Name: 'District of Columbia'),
    (Code: 'FL'; Name: 'Florida'), (Code: 'GA'; Name: 'Georgia'), (Code: 'HI'; Name: 'Hawaii'), (Code: 'ID'; Name: 'Idaho'), (Code: 'IL'; Name: 'Illinois'),
    (Code: 'IN'; Name: 'Indiana'), (Code: 'IA'; Name: 'Iowa'), (Code: 'KS'; Name: 'Kansas'), (Code: 'KY'; Name: 'Kentucky'), (Code: 'LA'; Name: 'Louisiana'),
    (Code: 'ME'; Name: 'Maine'), (Code: 'MD'; Name: 'Maryland'), (Code: 'MA'; Name: 'Massachusetts'), (Code: 'MI'; Name: 'Michigan'), (Code: 'MN'; Name: 'Minnesota'),
    (Code: 'MS'; Name: 'Mississippi'), (Code: 'MO'; Name: 'Missouri'), (Code: 'MT'; Name: 'Montana'), (Code: 'NE'; Name: 'Nebraska'), (Code: 'NV'; Name: 'Nevada'),
    (Code: 'NH'; Name: 'New Hampshire'), (Code: 'NJ'; Name: 'New Jersey'), (Code: 'NM'; Name: 'New Mexico'), (Code: 'NY'; Name: 'New York'),
    (Code: 'NC'; Name: 'North Carolina'), (Code: 'ND'; Name: 'North Dakota'), (Code: 'OH'; Name: 'Ohio'), (Code: 'OK'; Name: 'Oklahoma'), (Code: 'OR'; Name: 'Oregon'),
    (Code: 'PA'; Name: 'Pennsylvania'), (Code: 'RI'; Name: 'Rhode Island'), (Code: 'SC'; Name: 'South Carolina'), (Code: 'SD'; Name: 'South Dakota'),
    (Code: 'TN'; Name: 'Tennessee'), (Code: 'TX'; Name: 'Texas'), (Code: 'UT'; Name: 'Utah'), (Code: 'VT'; Name: 'Vermont'), (Code: 'VA'; Name: 'Virginia'),
    (Code: 'WA'; Name: 'Washington'), (Code: 'WV'; Name: 'West Virginia'), (Code: 'WI'; Name: 'Wisconsin'), (Code: 'WY'; Name: 'Wyoming'), (Code: 'PR'; Name: 'Puerto Rico'),
    (Code: 'GU'; Name: 'Guam'), (Code: 'VI'; Name: 'Virgin Islands'), (Code: 'AS'; Name: 'American Samoa'), (Code: 'MP'; Name: 'Northern Mariana Islands'),
    (Code: 'AB'; Name: 'Alberta'), (Code: 'BC'; Name: 'British Columbia'), (Code: 'MB'; Name: 'Manitoba'), (Code: 'NB'; Name: 'New Brunswick'),
    (Code: 'NL'; Name: 'Newfoundland and Labrador'), (Code: 'NS'; Name: 'Nova Scotia'), (Code: 'NT'; Name: 'Northwest Territories'), (Code: 'NU'; Name: 'Nunavut'),
    (Code: 'ON'; Name: 'Ontario'), (Code: 'PE'; Name: 'Prince Edward Island'), (Code: 'QC'; Name: 'Quebec'), (Code: 'SK'; Name: 'Saskatchewan'), (Code: 'YT'; Name: 'Yukon'));

  Countries: array[0..47] of TCountry = (
    (Code: 'US'; Dial: '1'; Trunk: ''; Names: 'United States|United States of America|USA|U.S.A.|Vereinigte Staaten|Vereinigte Staaten von Amerika|États-Unis|Estados Unidos'),
    (Code: 'CA'; Dial: '1'; Trunk: ''; Names: 'Canada|Kanada|Canadá'),
    (Code: 'GB'; Dial: '44'; Trunk: '0'; Names: 'United Kingdom|Great Britain|UK|Vereinigtes Königreich|Großbritannien|Royaume-Uni|Reino Unido'),
    (Code: 'IE'; Dial: '353'; Trunk: '0'; Names: 'Ireland|Irland|Irlande|Irlanda'),
    (Code: 'DE'; Dial: '49'; Trunk: '0'; Names: 'Germany|Deutschland|Allemagne|Alemania'),
    (Code: 'AT'; Dial: '43'; Trunk: '0'; Names: 'Austria|Österreich|Autriche'),
    (Code: 'CH'; Dial: '41'; Trunk: '0'; Names: 'Switzerland|Schweiz|Suisse|Suiza|Svizzera'),
    (Code: 'LI'; Dial: '423'; Trunk: ''; Names: 'Liechtenstein'),
    (Code: 'FR'; Dial: '33'; Trunk: '0'; Names: 'France|Frankreich|Francia'),
    (Code: 'BE'; Dial: '32'; Trunk: '0'; Names: 'Belgium|Belgien|Belgique|België|Bélgica'),
    (Code: 'LU'; Dial: '352'; Trunk: ''; Names: 'Luxembourg|Luxemburg|Luxemburgo'),
    (Code: 'NL'; Dial: '31'; Trunk: '0'; Names: 'Netherlands|The Netherlands|Niederlande|Pays-Bas|Países Bajos|Nederland'),
    (Code: 'ES'; Dial: '34'; Trunk: ''; Names: 'Spain|Spanien|Espagne|España'),
    (Code: 'PT'; Dial: '351'; Trunk: ''; Names: 'Portugal'),
    (Code: 'IT'; Dial: '39'; Trunk: ''; Names: 'Italy|Italien|Italie|Italia'),
    (Code: 'MC'; Dial: '377'; Trunk: ''; Names: 'Monaco|Mónaco'),
    (Code: 'DK'; Dial: '45'; Trunk: ''; Names: 'Denmark|Dänemark|Danemark|Dinamarca|Danmark'),
    (Code: 'SE'; Dial: '46'; Trunk: '0'; Names: 'Sweden|Schweden|Suède|Suecia|Sverige'),
    (Code: 'NO'; Dial: '47'; Trunk: ''; Names: 'Norway|Norwegen|Norvège|Noruega|Norge'),
    (Code: 'FI'; Dial: '358'; Trunk: '0'; Names: 'Finland|Finnland|Finlande|Finlandia|Suomi'),
    (Code: 'IS'; Dial: '354'; Trunk: ''; Names: 'Iceland|Island|Islande|Islandia'),
    (Code: 'PL'; Dial: '48'; Trunk: ''; Names: 'Poland|Polen|Pologne|Polonia|Polska'),
    (Code: 'CZ'; Dial: '420'; Trunk: ''; Names: 'Czech Republic|Czechia|Tschechien|Tschechische Republik|Tchéquie|République tchèque|República Checa|Chequia'),
    (Code: 'SK'; Dial: '421'; Trunk: '0'; Names: 'Slovakia|Slowakei|Slovaquie|Eslovaquia'),
    (Code: 'HU'; Dial: '36'; Trunk: '06'; Names: 'Hungary|Ungarn|Hongrie|Hungría'),
    (Code: 'RO'; Dial: '40'; Trunk: '0'; Names: 'Romania|Rumänien|Roumanie|Rumania'),
    (Code: 'BG'; Dial: '359'; Trunk: '0'; Names: 'Bulgaria|Bulgarien|Bulgarie'),
    (Code: 'GR'; Dial: '30'; Trunk: ''; Names: 'Greece|Griechenland|Grèce|Grecia'),
    (Code: 'HR'; Dial: '385'; Trunk: '0'; Names: 'Croatia|Kroatien|Croatie|Croacia'),
    (Code: 'SI'; Dial: '386'; Trunk: '0'; Names: 'Slovenia|Slowenien|Slovénie|Eslovenia'),
    (Code: 'EE'; Dial: '372'; Trunk: ''; Names: 'Estonia|Estland|Estonie'),
    (Code: 'LV'; Dial: '371'; Trunk: ''; Names: 'Latvia|Lettland|Lettonie|Letonia'),
    (Code: 'LT'; Dial: '370'; Trunk: '0'; Names: 'Lithuania|Litauen|Lituanie|Lituania'),
    (Code: 'UA'; Dial: '380'; Trunk: '0'; Names: 'Ukraine|Ucrania'),
    (Code: 'TR'; Dial: '90'; Trunk: '0'; Names: 'Turkey|Türkiye|Türkei|Turquie|Turquía'),
    (Code: 'IL'; Dial: '972'; Trunk: '0'; Names: 'Israel|Israël'),
    (Code: 'MX'; Dial: '52'; Trunk: ''; Names: 'Mexico|Mexiko|Mexique|México'),
    (Code: 'BR'; Dial: '55'; Trunk: '0'; Names: 'Brazil|Brasilien|Brésil|Brasil'),
    (Code: 'AR'; Dial: '54'; Trunk: '0'; Names: 'Argentina|Argentinien|Argentine'),
    (Code: 'CL'; Dial: '56'; Trunk: ''; Names: 'Chile|Chili'),
    (Code: 'CO'; Dial: '57'; Trunk: ''; Names: 'Colombia|Kolumbien|Colombie'),
    (Code: 'AU'; Dial: '61'; Trunk: '0'; Names: 'Australia|Australien|Australie'),
    (Code: 'NZ'; Dial: '64'; Trunk: '0'; Names: 'New Zealand|Neuseeland|Nouvelle-Zélande|Nueva Zelanda'),
    (Code: 'JP'; Dial: '81'; Trunk: '0'; Names: 'Japan|Japon|Japón'),
    (Code: 'KR'; Dial: '82'; Trunk: '0'; Names: 'South Korea|Korea, Republic of|Südkorea|Corée du Sud|Corea del Sur'),
    (Code: 'SG'; Dial: '65'; Trunk: ''; Names: 'Singapore|Singapur|Singapour'),
    (Code: 'IN'; Dial: '91'; Trunk: '0'; Names: 'India|Indien|Inde'),
    (Code: 'ZA'; Dial: '27'; Trunk: '0'; Names: 'South Africa|Südafrika|Afrique du Sud|Sudáfrica'));

  // ---- words ----

// Small letters without accents, one space between words and at both ends. A
// capital or a digit inside a word starts another: cardNumber1 is three words.
function Plain(const S: string): string;
const
  // U+00C0 to U+00FF
  Latin: array[0..63] of string = ('a', 'a', 'a', 'a', 'a', 'a', 'ae', 'c', 'e', 'e', 'e', 'e', 'i', 'i', 'i', 'i', 'd', 'n', 'o', 'o', 'o', 'o', 'o', ' ',
    'o', 'u', 'u', 'u', 'u', 'y', 'th', 'ss', 'a', 'a', 'a', 'a', 'a', 'a', 'ae', 'c', 'e', 'e', 'e', 'e', 'i', 'i', 'i', 'i', 'd', 'n', 'o', 'o', 'o', 'o',
    'o', ' ', 'o', 'u', 'u', 'u', 'u', 'y', 'th', 'y');
type
  TSort = (soSpace, soLower, soUpper, soDigit);
var
  I: integer;
  Last, Now: TSort;
  Piece: string;
begin
  Result := ' ';
  Last := soSpace;
  I := 1;
  while I <= Length(S) do
  begin
    Piece := '';
    Now := soSpace;
    case S[I] of
      'a'..'z':
      begin
        Piece := S[I];
        Now := soLower;
      end;
      'A'..'Z':
      begin
        Piece := LowerCase(S[I]);
        Now := soUpper;
      end;
      '0'..'9':
      begin
        Piece := S[I];
        Now := soDigit;
      end;
      #$C3:
        if (I < Length(S)) and (S[I + 1] in [#$80..#$BF]) then
        begin
          Inc(I);
          Piece := Trim(Latin[Ord(S[I]) - $80]);
          if Piece <> '' then
            if (S[I] < #$A0) and (S[I] <> #$9F) then
              Now := soUpper
            else
              Now := soLower;
        end;
      #$CC, #$CD:   // an accent by itself
      begin
        Inc(I, 2);
        Continue;
      end;
      #$C2, #$E2:   // signs and typographic quotes
        Inc(I, IfThen(S[I] = #$C2, 1, 2));
      #$80..#$C1, #$C4..#$CB, #$CE..#$E1, #$E3..#$FF:
      begin
        Piece := S[I];
        Now := soLower;
      end;
    end;
    if (Now <> Last) and not ((Last = soUpper) and (Now = soLower)) and not EndsStr(' ', Result) then
      Result := Result + ' ';
    Result := Result + Piece;
    Last := Now;
    Inc(I);
  end;
  if not EndsStr(' ', Result) then
    Result := Result + ' ';
end;

function Has(const Text: string; const Words: TWords): boolean;
var
  W: string;
begin
  for W in Words do
    if Pos(' ' + W + ' ', Text) > 0 then
      Exit(True);
  Result := False;
end;

function WithoutFiller(const Text: string): string;
var
  W: string;
begin
  Result := ' ';
  for W in Trim(Text).Split([' ']) do
    if (W <> '') and not AnsiMatchStr(W, Filler) then
      Result := Result + W + ' ';
end;

function IsAny(const Text: string; const Words: TWords): boolean;
begin
  Result := AnsiMatchStr(Trim(Text), Words);
end;

function DigitsOf(const S: string): string;
var
  C: char;
begin
  Result := '';
  for C in S do
    if C in ['0'..'9'] then
      Result := Result + C;
end;

// ---- dates ----

type
  TDatePart = (dpDay, dpMonth, dpYear);

  TPatternPart = record
    Part: TDatePart;
    Size: integer;
    Before: string;   // what stands between it and the one before
  end;
  TDatePattern = array of TPatternPart;

// How a text says a date is to be written, as in MM / YY or TT.MM.JJJJ, or
// nothing.
function PatternIn(const Text: string): TDatePattern;
const
  Letters = ['a'..'z', 'A'..'Z', #$80..#$FF];
  MostBetween = 3;

  function PatternAt(I: integer): TDatePattern;
  var
    Start: integer;
    Between: string;
    Part: TPatternPart;
    C: char;
  begin
    Result := nil;
    Between := '';
    repeat
      Start := I;
      C := UpCase(Text[I]);
      while (I <= Length(Text)) and (UpCase(Text[I]) = C) do
        Inc(I);
      Part.Before := Between;
      Part.Size := I - Start;
      case C of
        'D', 'T': Part.Part := dpDay;
        'M': Part.Part := dpMonth;
        'Y', 'J', 'A': Part.Part := dpYear;
        else
          Part.Size := 0;
      end;
      // the French day; a year never comes first in this short form
      if (C = 'J') and (Part.Size = 2) and (Result = nil) then
        Part.Part := dpDay;
      if (Part.Size <> 2) and ((Part.Size <> 4) or (Part.Part <> dpYear)) then
      begin
        // the next word already, or no pattern at all
        if Between = '' then
          Result := nil;
        Exit;
      end;
      Insert(Part, Result, Length(Result));
      Start := I;
      while (I <= Length(Text)) and not (Text[I] in Letters + ['0'..'9']) do
        Inc(I);
      Between := Copy(Text, Start, I - Start);
    until (I > Length(Text)) or not (Text[I] in Letters) or (Length(Between) > MostBetween);
  end;

var
  I: integer;
begin
  for I := 1 to Length(Text) do
    if (Text[I] in Letters) and ((I = 1) or not (Text[I - 1] in Letters)) then
    begin
      Result := PatternAt(I);
      if Length(Result) >= 2 then
        Exit;
    end;
  Result := nil;
end;

function HasPart(const Pattern: TDatePattern; Part: TDatePart): boolean;
var
  P: TPatternPart;
begin
  for P in Pattern do
    if P.Part = Part then
      Exit(True);
  Result := False;
end;

function ByPattern(const Pattern: TDatePattern; Year, Month, Day: integer): string;
var
  P: TPatternPart;
begin
  Result := '';
  for P in Pattern do
  begin
    Result := Result + P.Before;
    case P.Part of
      dpDay: Result := Result + Format('%.2d', [Day]);
      dpMonth: Result := Result + Format('%.2d', [Month]);
      dpYear: if P.Size = 2 then
          Result := Result + Format('%.2d', [Year mod 100])
        else
          Result := Result + Format('%.4d', [Year]);
    end;
  end;
end;

// The month a word names in one of the languages, also cut short, or 0.
function MonthNamed(const word: string): integer;
var
  M, L: integer;
begin
  Result := 0;
  if Length(word) < 3 then
    Exit;
  for M := 1 to 12 do
    for L := 0 to 3 do
      if StartsStr(word, MonthNames[M, L]) then
      begin
        if (Result <> 0) and (Result <> M) then
          Exit(0);
        Result := M;
      end;
end;

// "04", "4", "April" and "04 - Apr", or 0.
function MonthOf(const Choice: string): integer;
var
  W: string;
  ByName, ByNumber, N: integer;
begin
  ByName := 0;
  ByNumber := 0;
  for W in Trim(Plain(Choice)).Split([' ']) do
    if TryStrToInt(W, N) then
    begin
      if (ByNumber <> 0) or (N < 1) or (N > 12) then
        Exit(0);
      ByNumber := N;
    end
    else
    begin
      N := MonthNamed(W);
      if (N = 0) or (ByName <> 0) then
        Exit(0);
      ByName := N;
    end;
  if (ByName <> 0) and (ByNumber <> 0) and (ByName <> ByNumber) then
    Exit(0);
  Result := Max(ByName, ByNumber);
end;

function NumberOf(const Choice: string): integer;
begin
  Result := StrToIntDef(Trim(Choice), -1);
end;

function IsMonthList(const Box: TFormBox): boolean;
var
  C: string;
  N: integer;
begin
  N := 0;
  for C in Box.Choices do
    if MonthOf(C) > 0 then
      Inc(N);
  Result := (N = 12) and (Length(Box.Choices) <= 14);
end;

function IsDayList(const Box: TFormBox): boolean;
var
  C: string;
  N: integer;
begin
  N := 0;
  for C in Box.Choices do
    if InRange(NumberOf(C), 1, 31) then
      Inc(N);
  Result := (N = 31) and (Length(Box.Choices) <= 33);
end;

// The first and the last year of a drop-down for years.
function IsYearList(const Box: TFormBox; out First, Last: integer): boolean;
var
  C: string;
  N, Count: integer;
begin
  First := MaxInt;
  Last := 0;
  Count := 0;
  for C in Box.Choices do
  begin
    N := NumberOf(C);
    if (N >= 20) and (N <= 99) and (Length(Trim(C)) = 2) then
      Inc(N, 2000);
    if (N < 1880) or (N > 2199) then
      Continue;
    Inc(Count);
    First := Min(First, N);
    Last := Max(Last, N);
  end;
  Result := (Count >= 3) and (Count >= Length(Box.Choices) - 2);
end;

// ---- one box by itself ----

function IsDialList(const Box: TFormBox): boolean;
var
  C: string;
  N: integer;
begin
  N := 0;
  for C in Box.Choices do
    if Pos('+', C) > 0 then
      Inc(N);
  Result := (N > 0) and (N >= Length(Box.Choices) - 2);
end;

// What one of the names of a box says. Raw is the same text as the page has it.
procedure Judge(const Raw: string; Choice: boolean; out Field: TFormField; out Weak: TWeak);
var
  T, Bare: string;
  Pattern: TDatePattern;
  Day, Month, Year: boolean;

  function Found(const Words: TWords; AField: TFormField): boolean;
  begin
    Result := Has(T, Words);
    if Result then
      Field := AField;
  end;

begin
  Field := ffNone;
  Weak := wkNone;
  T := Plain(Raw);
  if Trim(T) = '' then
    Exit;
  Bare := WithoutFiller(T);
  Pattern := PatternIn(Raw);
  Day := Has(T, DayWords);
  Month := Has(T, MonthWords);
  Year := Has(T, YearWords);

  if Has(T, BirthWords) then
  begin
    if Has(T, BirthOther) then
      Exit;
    Field := ffBirthday;
    if (Pattern = nil) and (Ord(Day) + Ord(Month) + Ord(Year) = 1) then
      if Day then
        Field := ffBirthDayOfMonth
      else if Month then
        Field := ffBirthMonth
      else
        Field := ffBirthYear;
    Exit;
  end;

  // the card
  if Has(T, StartWords) or Found(CodeWords, ffCardCode) or Found(HolderWords, ffCardHolder) then
    Exit;
  if Has(T, ExpiryWords) then
  begin
    Field := ffExpiry;
    if (Month or Has(T, ExpiryMonths)) and not Year then
      Field := ffExpiryMonth
    else if (Year or Has(T, ExpiryYears)) and not Month then
      Field := ffExpiryYear;
    Exit;
  end;
  if Found(NumberWords, ffCardNumber) then
    Exit;
  if IsAny(Bare, NumberAlone) then
  begin
    Field := ffCardNumber;
    Exit;
  end;
  if Pattern <> nil then
  begin
    // any other date could be for anything
    if (Length(Pattern) = 2) and HasPart(Pattern, dpMonth) then
      Field := ffExpiry;
    Exit;
  end;
  if Has(T, PerhapsCode) or IsAny(Bare, ['code']) then
  begin
    Weak := wkCode;
    Exit;
  end;

  // the person
  if Found(EmailWords, ffEmail) then
    Exit;
  if Has(T, PhoneWords) then
  begin
    if Has(T, ExtensionWords) then
      Exit;
    Field := ffPhone;
    if Has(T, DialWords) then
      Field := ffPhoneCountry
    else if Has(T, AreaWords) then
      Field := ffPhoneArea
    else if Choice then
      Field := ffNone;
    Exit;
  end;
  if Has(T, ['dial code', 'dialcode', 'calling code', 'landervorwahl', 'landesvorwahl', 'indicatif pays']) then
  begin
    Field := ffPhoneCountry;
    Exit;
  end;
  if Has(T, ['area code', 'areacode', 'vorwahl', 'ortsvorwahl', 'codigo de area']) then
  begin
    Field := ffPhoneArea;
    Exit;
  end;

  // one box for two of them fits neither
  if Found(CountryWords, ffCountry) or IsAny(Bare, ['land']) then
  begin
    Field := ffCountry;
    Exit;
  end;
  if Has(T, PostWords) then
  begin
    if not Has(T, CityWords) then
      Field := ffPostCode;
    Exit;
  end;
  if Has(T, CityWords) then
  begin
    if not Has(T, RegionWords) then
      Field := ffCity;
    Exit;
  end;
  if Found(RegionWords, ffRegion) then
    Exit;
  if Has(T, ['county']) then
  begin
    Weak := wkCounty;
    Exit;
  end;

  if Found(FullNames, ffFullName) or (Has(T, FirstNames) and Has(T, LastNames)) or IsAny(Bare, Recipients) then
  begin
    Field := ffFullName;
    Exit;
  end;
  if Found(MiddleNames, ffMiddleName) or IsAny(Bare, ['mi', 'm i']) then
  begin
    Field := ffMiddleName;
    Exit;
  end;
  if Found(FirstNames, ffFirstName) or Found(LastNames, ffLastName) then
    Exit;

  if Found(Line2Sure, ffStreet2) or Has(T, Line3) or Found(Line1, ffStreet) then
    Exit;
  if Has(T, HouseWords) then
  begin
    Field := ffHouseNumber;
    if Has(T, StreetName) then
      Field := ffStreet;
    Exit;
  end;
  if IsAny(Bare, ['nr']) then
  begin
    Field := ffHouseNumber;
    Exit;
  end;
  if Found(Line2Words, ffStreet2) or Found(StreetWords, ffStreet) or Found(CompanyWords, ffCompany) then
    Exit;

  if IsAny(Bare, ['name', 'nom', 'nombre']) then
    Weak := wkName
  else if IsAny(Bare, ['jj']) then
    Weak := wkDayOrYear
  else if Day and not Month and not Year then
    Weak := wkDay
  else if Month and not Day and not Year then
    Weak := wkMonth
  else if Year and not Day and not Month then
    Weak := wkYear;
end;

// The field an autocomplete attribute names. False when it names none.
function ByToken(const Attribute: string; out Field: TFormField; out Section: string): boolean;
var
  W, Last: string;
  T: TToken;
  I: integer;
  Words: TStringArray;
begin
  Field := ffNone;
  Section := '';
  Last := '';
  Words := LowerCase(Trim(Attribute)).Split([' ', #9, #10, #13], TStringSplitOptions.ExcludeEmpty);
  for W in Words do
    if StartsStr('section-', W) or (W = 'shipping') or (W = 'billing') then
      Section := Section + W + ' '
    else if W <> 'webauthn' then
      Last := W;
  if (Last = '') or (Last = 'on') or (Last = 'off') or (Last = 'nope') or (Last = 'false') then
    Exit(False);
  for I := 0 to High(Tokens) do
  begin
    T := Tokens[I];
    if T.Text = Last then
    begin
      if not AnsiMatchStr('fax', Words) and not AnsiMatchStr('pager', Words) then
        Field := T.Field;
      Exit(True);
    end;
  end;
  // a word of the list that is for none of these, and not just anything
  Result := AnsiMatchStr(Last, ['username', 'new-password', 'current-password', 'organization-title', 'honorific-prefix', 'honorific-suffix',
    'nickname', 'url', 'photo', 'sex', 'language', 'impp', 'transaction-currency', 'transaction-amount']);
end;

// Whether Closer is a part of what Wide says.
function Narrows(Wide, Closer: TFormField): boolean;
begin
  case Wide of
    ffExpiry: Result := Closer in [ffExpiryMonth, ffExpiryYear];
    ffBirthday: Result := Closer in [ffBirthDayOfMonth, ffBirthMonth, ffBirthYear];
    ffPhone: Result := Closer in [ffPhoneCountry, ffPhoneArea];
    ffStreet: Result := Closer in [ffStreet2, ffHouseNumber];
    else
      Result := False;
  end;
end;

// The day, month or year of a date.
function PartOf(Date: TFormField; Part: TWeak): TFormField;
begin
  Result := Date;
  case Part of
    wkDay: if Date = ffBirthday then
        Result := ffBirthDayOfMonth;
    wkMonth: if Date = ffBirthday then
        Result := ffBirthMonth
      else
        Result := ffExpiryMonth;
    wkYear: if Date = ffBirthday then
        Result := ffBirthYear
      else
        Result := ffExpiryYear;
  end;
end;

function JudgeBox(const Box: TFormBox): TGuess;
var
  Names: array[0..3] of string;
  All: string;
  I, First, Last: integer;
  F: TFormField;
  W: TWeak;
begin
  Result := Default(TGuess);
  if Box.Kind = bkOther then
    Exit;
  Names[0] := Box.Name;
  Names[1] := Box.HtmlName;
  Names[2] := Box.HtmlID;
  Names[3] := Box.Hint;
  All := Plain(Box.Name + ' | ' + Box.HtmlName + ' | ' + Box.HtmlID + ' | ' + Box.Hint);
  Result.Told := ByToken(Box.AutoComplete, Result.Field, Result.Section);
  if not Result.Told then
  begin
    if Has(All, Never) or Has(All, NoCard) or AnsiMatchText(Box.InputType, ['search', 'url']) then
      Exit;
    for I := 0 to High(Names) do
    begin
      Judge(Names[I], Box.Kind = bkChoice, F, W);
      if F <> ffNone then
      begin
        if (Result.Field = ffNone) or Narrows(Result.Field, F) then
          Result.Field := F
        else if (F <> Result.Field) and not Narrows(F, Result.Field) then
          Result.Doubt := True;
      end
      else if (W <> wkNone) and (Result.Weak = wkNone) then
        Result.Weak := W;
    end;
    // "Month" says which part of it
    if Result.Field in [ffExpiry, ffBirthday] then
      Result.Field := PartOf(Result.Field, Result.Weak);
    if Result.Field <> ffNone then
      Result.Weak := wkNone
    else if Result.Weak = wkNone then
      case LowerCase(Box.InputType) of
        'email': Result.Field := ffEmail;
        'tel': if Trim(All) = '' then
            Result.Field := ffPhone;
      end;
  end;
  if Result.Section = '' then
    if Has(All, ShippingWords) then
      Result.Section := 'shipping'
    else if Has(All, BillingWords) then
      Result.Section := 'billing';

  // what a drop-down has to choose from tells more than its name
  if Box.Kind = bkChoice then
  begin
    if IsDialList(Box) then
      Result.Field := ffPhoneCountry
    else if Result.Field in [ffExpiry, ffBirthday] then
    begin
      if IsMonthList(Box) then
        Result.Field := PartOf(Result.Field, wkMonth)
      else if IsYearList(Box, First, Last) then
        Result.Field := PartOf(Result.Field, wkYear)
      else if IsDayList(Box) then
        Result.Field := PartOf(Result.Field, wkDay);
    end
    else if (Result.Field = ffNone) and (Result.Weak = wkNone) and not Result.Told then
      if IsMonthList(Box) then
        Result.Weak := wkMonth
      else if IsYearList(Box, First, Last) then
        Result.Weak := wkYear;
    if not (Result.Field in [ffExpiry, ffExpiryMonth, ffExpiryYear, ffPhoneCountry, ffCity, ffRegion, ffCountry, ffBirthDayOfMonth, ffBirthMonth, ffBirthYear]) then
      Result.Field := ffNone;
    if Result.Weak in [wkName, wkCode] then
      Result.Weak := wkNone;
  end;

  // a gift card asks for a number and a code too, whatever the page calls them
  if (Result.Field in CardBoxes) and Has(All, NoCard) then
    Result.Field := ffNone;
  if ((Result.Field = ffCardCode) or (Result.Weak = wkCode)) and Has(All, SentCode) and not Has(All, ['card verification', 'verification value']) then
  begin
    Result.Field := ffNone;
    Result.Weak := wkNone;
  end;
  // what is typed there is hidden, so it is a password unless it is the card's
  if (Box.Kind = bkPassword) and not (Result.Field in SecretBoxes) and (Result.Weak <> wkCode) then
  begin
    Result.Field := ffNone;
    Result.Weak := wkNone;
  end;
end;

function MayBeFormBox(const Box: TFormBox): boolean;
var
  G: TGuess;
begin
  G := JudgeBox(Box);
  // the second to fourth box for a card number often have no name at all
  Result := (G.Field <> ffNone) or (G.Weak <> wkNone) or ((Box.Kind = bkText) and InRange(Box.MaxLength, 3, 4) and (Trim(Box.Name + Box.Hint) = ''));
end;

// ---- the boxes together ----

// On the same form. What a payment provider puts into frames belongs to the
// form around them, as each box can be in one of its own.
function Together(const A, B: TFormBox): boolean;
begin
  Result := ((A.Frame = B.Frame) and (A.Form = B.Form)) or ((A.Frame <> B.Frame) and ((A.Frame > 0) or (B.Frame > 0)));
end;

type

  { TFormReader }

  TFormReader = class
  private
    FBoxes: TFormBoxes;
    FGuesses: TGuesses;
    FParts: array of integer;
    // The next box of the form in that direction, or -1.
    function Beside(Index, Step: integer): integer;
    // Whether one of the boxes up to Reach before or after it is for one of Fields.
    function Near(Index, Reach: integer; Fields: array of TFormField): boolean;
    function NearCard(Index, Reach: integer): boolean;
    function AnyOf(Index: integer; Field: TFormField): boolean;
    procedure FindParts;
    procedure FindPhoneParts;
    procedure FindCodes;
    procedure FindDates;
    procedure FindNames;
    procedure DropLone;
    function Sections: TIntegerDynArray;
  public
    constructor Create(const Boxes: TFormBoxes);
    function Meanings: TFormMeanings;
  end;

constructor TFormReader.Create(const Boxes: TFormBoxes);
var
  I: integer;
begin
  inherited Create;
  FBoxes := Boxes;
  SetLength(FGuesses, Length(Boxes));
  SetLength(FParts, Length(Boxes));
  for I := 0 to High(Boxes) do
    FGuesses[I] := JudgeBox(Boxes[I]);
end;

function TFormReader.Beside(Index, Step: integer): integer;
begin
  Result := Index + Step;
  while (Result >= 0) and (Result <= High(FBoxes)) do
  begin
    // what nobody sees does not stand between two others
    if Together(FBoxes[Index], FBoxes[Result]) and not FBoxes[Result].Hidden then
      Exit;
    Result := Result + Step;
  end;
  Result := -1;
end;

function TFormReader. Near(Index, Reach: integer; Fields: array of TFormField): boolean;
var
  Way, I, N: integer;
  F: TFormField;
begin
  for Way := 0 to 1 do
  begin
    I := Index;
    for N := 1 to Reach do
    begin
      I := Beside(I, IfThen(Way = 0, -1, 1));
      if I < 0 then
        Break;
      for F in Fields do
        if FGuesses[I].Field = F then
          Exit(True);
    end;
  end;
  Result := False;
end;

function TFormReader.NearCard(Index, Reach: integer): boolean;
begin
  Result := Near(Index, Reach, [ffCardNumber, ffCardHolder, ffExpiry, ffExpiryMonth, ffExpiryYear, ffCardCode]);
end;

function TFormReader.AnyOf(Index: integer; Field: TFormField): boolean;
var
  I: integer;
begin
  for I := 0 to High(FBoxes) do
    if (I <> Index) and (FGuesses[I].Field = Field) and Together(FBoxes[Index], FBoxes[I]) then
      Exit(True);
  Result := False;
end;

// Four boxes of four digits, the first of them named. A single short one asks
// for the last digits of a card the site knows.
procedure TFormReader.FindParts;
const
  PartSize = 4;
var
  I, N, P: integer;
  At: array[1..4] of integer;
  Whole: boolean;
begin
  for I := 0 to High(FBoxes) do
  begin
    if (FGuesses[I].Field <> ffCardNumber) or (FParts[I] > 0) then
      Continue;
    N := 0;
    P := I;
    Whole := True;
    while (P >= 0) and (N < 4) and Whole do
    begin
      Whole := (FBoxes[P].Kind in [bkText, bkPassword]) and ((FGuesses[P].Field = ffCardNumber) or ((FGuesses[P].Field = ffNone) and (FGuesses[P].Weak = wkNone))) and
        ((FBoxes[P].MaxLength = PartSize) or ((FBoxes[P].MaxLength = 0) and (FGuesses[P].Field = ffCardNumber)));
      if Whole then
      begin
        Inc(N);
        At[N] := P;
        P := Beside(P, 1);
      end;
    end;
    if N = 4 then
      for P := 1 to 4 do
      begin
        FGuesses[At[P]].Field := ffCardNumber;
        FParts[At[P]] := P;
      end
    else if (FBoxes[I].MaxLength > 0) and (FBoxes[I].MaxLength < 12) then
      FGuesses[I].Field := ffNone;
  end;
end;

// A number of the US in boxes of three, three and four digits.
procedure TFormReader.FindPhoneParts;
var
  I, Second, Third: integer;

  function Unnamed(Index: integer): boolean;
  begin
    Result := (Index >= 0) and (FBoxes[Index].Kind = bkText) and ((FGuesses[Index].Field = ffPhone) or ((FGuesses[Index].Field = ffNone) and (FGuesses[Index].Weak = wkNone)));
  end;

begin
  for I := 0 to High(FBoxes) do
    if (FGuesses[I].Field in [ffPhone, ffPhoneArea]) and (FBoxes[I].MaxLength = 3) then
    begin
      Second := Beside(I, 1);
      if not Unnamed(Second) then
        Continue;
      Third := Beside(Second, 1);
      if (FBoxes[Second].MaxLength = 3) and Unnamed(Third) and (FBoxes[Third].MaxLength = 4) then
      begin
        FGuesses[I].Field := ffPhoneArea;
        FGuesses[Second].Field := ffPhonePrefix;
        FGuesses[Third].Field := ffPhoneSuffix;
      end;
    end;
end;

// "Code" beside the number of a card is the one on its back.
procedure TFormReader.FindCodes;
const
  Reach = 4;
var
  I: integer;
begin
  for I := 0 to High(FBoxes) do
  begin
    if (FGuesses[I].Weak = wkCode) and ((FBoxes[I].MaxLength = 0) or InRange(FBoxes[I].MaxLength, 3, 4)) and AnyOf(I, ffCardNumber) and NearCard(I, Reach) then
      FGuesses[I].Field := ffCardCode;
    if (FGuesses[I].Field = ffCardCode) and not FGuesses[I].Told and not InRange(FBoxes[I].MaxLength, 3, 5) and (FBoxes[I].MaxLength > 0) then
      FGuesses[I].Field := ffNone;
  end;
end;

procedure TFormReader.FindDates;
const
  Reach = 3;
var
  I, J, Before, After, First, Last: integer;
  Birth: boolean;

  function WeakOf(Index: integer): TWeak;
  begin
    Result := wkNone;
    if Index >= 0 then
      Result := FGuesses[Index].Weak;
  end;

  function IsMonth(Index: integer): boolean;
  begin
    Result := (WeakOf(Index) = wkMonth) or ((Index >= 0) and (FGuesses[Index].Field in [ffExpiryMonth, ffBirthMonth]));
  end;

begin
  // both boxes for it can have the same label
  for I := 0 to High(FBoxes) do
  begin
    After := Beside(I, 1);
    if (After >= 0) and (FGuesses[I].Field = ffExpiry) and (FGuesses[After].Field = ffExpiry) and (FBoxes[I].MaxLength = 2) and InRange(FBoxes[After].MaxLength, 2, 4) then
    begin
      FGuesses[I].Field := ffExpiryMonth;
      FGuesses[After].Field := ffExpiryYear;
    end;
  end;
  for I := 0 to High(FBoxes) do
    if FGuesses[I].Weak = wkDayOrYear then
      if IsMonth(Beside(I, -1)) then
        FGuesses[I].Weak := wkYear
      else
        FGuesses[I].Weak := wkDay;
  for I := 0 to High(FBoxes) do
  begin
    if not (FGuesses[I].Weak in [wkDay, wkMonth, wkYear]) or (FGuesses[I].Field <> ffNone) then
      Continue;
    Before := Beside(I, -1);
    After := Beside(I, 1);
    // three boxes for a date are a birthday only when something says so
    Birth := Near(I, 2, [ffBirthday, ffBirthDayOfMonth, ffBirthMonth, ffBirthYear]);
    // as years do that go back a lifetime
    for J := Max(0, I - 2) to Min(High(FBoxes), I + 2) do
      if (WeakOf(J) = wkYear) and Together(FBoxes[I], FBoxes[J]) and IsYearList(FBoxes[J], First, Last) and (First < 1960) then
        Birth := True;
    if Birth then
      case FGuesses[I].Weak of
        wkDay: FGuesses[I].Field := ffBirthDayOfMonth;
        wkMonth: FGuesses[I].Field := ffBirthMonth;
        else
          FGuesses[I].Field := ffBirthYear;
      end
    else if (FGuesses[I].Weak <> wkDay) and (WeakOf(Before) <> wkDay) and (WeakOf(After) <> wkDay) and NearCard(I, Reach) then
      if FGuesses[I].Weak = wkMonth then
        FGuesses[I].Field := ffExpiryMonth
      else
        FGuesses[I].Field := ffExpiryYear;
  end;
end;

// "Name" is the one on the card beside a card, the last name beside a first
// name, and the whole name with an address or an e-mail box.
procedure TFormReader.FindNames;
var
  I, Before, After: integer;

  function FieldOf(Index: integer): TFormField;
  begin
    Result := ffNone;
    if Index >= 0 then
      Result := FGuesses[Index].Field;
  end;

begin
  for I := 0 to High(FBoxes) do
    case FGuesses[I].Weak of
      wkCounty: if not AnyOf(I, ffRegion) then
          FGuesses[I].Field := ffRegion;
      wkName:
      begin
        Before := Beside(I, -1);
        After := Beside(I, 1);
        if (FieldOf(Before) in [ffFirstName, ffMiddleName]) or (FieldOf(After) = ffFirstName) then
          FGuesses[I].Field := ffLastName
        else if (FieldOf(After) = ffLastName) or ((FieldOf(After) = ffMiddleName) and AnyOf(I, ffLastName)) then
          FGuesses[I].Field := ffFirstName
        else if (FieldOf(After) in CardBoxes) or ((FieldOf(Before) in CardBoxes) and not (FieldOf(After) in PersonBoxes)) then
        begin
          if not AnyOf(I, ffCardHolder) then
            FGuesses[I].Field := ffCardHolder;
        end
        else if AnyOf(I, ffStreet) or AnyOf(I, ffEmail) or AnyOf(I, ffPhone) or AnyOf(I, ffPostCode) then
          FGuesses[I].Field := ffFullName;
      end;
    end;
end;

// The month something runs out on a page without a card is not the card's.
procedure TFormReader.DropLone;
var
  I, J: integer;
  Card: boolean;
begin
  for I := 0 to High(FBoxes) do
    if (FGuesses[I].Field in [ffExpiry, ffExpiryMonth, ffExpiryYear]) and not FGuesses[I].Told then
    begin
      Card := False;
      for J := 0 to High(FBoxes) do
        Card := Card or ((FGuesses[J].Field in [ffCardNumber, ffCardHolder, ffCardCode]) and Together(FBoxes[I], FBoxes[J]));
      if not Card then
        FGuesses[I].Field := ffNone;
    end;
end;

// Two addresses in one form: the page names them, or the same field comes again.
function TFormReader.Sections: TIntegerDynArray;
var
  I, J, Now, Count: integer;
  Name: string;
  Seen: TFormFieldSet;

  procedure Start(Number: integer);
  begin
    Now := Number;
    Seen := [];
    Name := '';
  end;

begin
  Result := nil;
  SetLength(Result, Length(FBoxes));
  Count := 1;
  Start(1);
  for I := 0 to High(FBoxes) do
  begin
    if not (FGuesses[I].Field in PersonBoxes) then
      Continue;
    if (FGuesses[I].Section <> '') and (Name <> '') and (FGuesses[I].Section <> Name) then
    begin
      // back to one that was there before, or on to a new one
      J := I - 1;
      while (J >= 0) and ((Result[J] = 0) or (FGuesses[J].Section <> FGuesses[I].Section)) do
        Dec(J);
      if J >= 0 then
        Start(Result[J])
      else
      begin
        Inc(Count);
        Start(Count);
      end;
    end
    // an address is often asked for twice, to be sure
    else if (FGuesses[I].Field in Seen) and not (FGuesses[I].Field in [ffEmail, ffPhone]) then
    begin
      Inc(Count);
      Start(Count);
    end;
    if FGuesses[I].Section <> '' then
      Name := FGuesses[I].Section;
    Include(Seen, FGuesses[I].Field);
    Result[I] := Now;
  end;
end;

function TFormReader.Meanings: TFormMeanings;
var
  I: integer;
  Parts: TIntegerDynArray;
begin
  FindParts;
  FindPhoneParts;
  FindCodes;
  FindDates;
  FindNames;
  DropLone;
  Parts := Sections;
  Result := nil;
  SetLength(Result, Length(FBoxes));
  for I := 0 to High(FBoxes) do
  begin
    Result[I].Field := FGuesses[I].Field;
    Result[I].Part := FParts[I];
    if Result[I].Field <> ffCardNumber then
      Result[I].Part := 0;
    Result[I].Sure := not FGuesses[I].Doubt;
    Result[I].Section := Parts[I];
  end;
end;

function ReadForm(const Boxes: TFormBoxes): TFormMeanings;
var
  Reader: TFormReader;
begin
  Reader := TFormReader.Create(Boxes);
  try
    Result := Reader.Meanings;
  finally
    Reader.Free;
  end;
end;

function FormKindAt(const Boxes: TFormBoxes; const Meanings: TFormMeanings; Here: integer; out Kind: TEntryKind): boolean;
const
  // of a person, before it is worth a list
  LeastFields = 2;
var
  I, Count: integer;
  Seen: set of TFormField;
begin
  Kind := ekCard;
  Result := False;
  if (Here < 0) or (Here > High(Meanings)) or Boxes[Here].Hidden then
    Exit;
  if Meanings[Here].Field in CardBoxes then
    Exit(True);
  Kind := ekPerson;
  if not (Meanings[Here].Field in PersonBoxes) then
    Exit;
  Seen := [];
  Count := 0;
  for I := 0 to High(Boxes) do
    if (Meanings[I].Field in PersonBoxes) and not (Meanings[I].Field in Seen) and Together(Boxes[Here], Boxes[I]) and not Boxes[I].Hidden then
    begin
      Include(Seen, Meanings[I].Field);
      Inc(Count);
    end;
  Result := Count >= LeastFields;
end;

// ---- values ----

procedure SplitName(const Full: string; out First, Middle, Last: string);
const
  // these belong to the last name
  Particles: array[0..17] of string = ('van', 'von', 'der', 'den', 'de', 'del', 'della', 'di', 'da', 'dos', 'du', 'la', 'le', 'zu', 'zur', 'ten', 'ter', 'bin');
  Suffixes: array[0..5] of string = ('jr', 'jr.', 'sr', 'sr.', 'ii', 'iii');
var
  Words: TStringArray;
  I, From: integer;
begin
  First := '';
  Middle := '';
  Last := '';
  I := Pos(',', Full);
  if (I > 0) and not AnsiMatchText(Trim(Copy(Full, I + 1)), Suffixes) then
  begin
    // "Doe, Jane Q."
    Last := Trim(Copy(Full, 1, I - 1));
    Words := Trim(Copy(Full, I + 1)).Split([' '], TStringSplitOptions.ExcludeEmpty);
    From := Length(Words);
  end
  else
  begin
    Words := Trim(Full).Split([' '], TStringSplitOptions.ExcludeEmpty);
    if Length(Words) < 2 then
      Exit;
    From := High(Words);
    if (From > 1) and AnsiMatchText(Words[From], Suffixes) then
      Dec(From);
    while (From > 1) and AnsiMatchText(Words[From - 1], Particles) do
      Dec(From);
    Last := string.Join(' ', Words, From, Length(Words) - From);
  end;
  if From = 0 then
  begin
    Last := '';
    Exit;
  end;
  First := Words[0];
  Middle := string.Join(' ', Words, 1, From - 1);
end;

function JoinName(const First, Middle, Last: string): string;
var
  S: string;
begin
  Result := '';
  for S in [First, Middle, Last] do
    if Trim(S) <> '' then
      Result := Trim(Result + ' ' + Trim(S));
end;

// Its place in Countries by the code or a name in one of the languages, or -1.
function CountryIndex(const S: string): integer;
var
  I: integer;
  N: string;
begin
  if Trim(S) <> '' then
    for I := 0 to High(Countries) do
    begin
      if SameText(Trim(S), Countries[I].Code) then
        Exit(I);
      for N in Countries[I].Names.Split(['|']) do
        if Plain(N) = Plain(S) then
          Exit(I);
    end;
  Result := -1;
end;

function RegionIndex(const S: string): integer;
begin
  for Result := 0 to High(Regions) do
    if SameText(Trim(S), Regions[Result].Code) or (Plain(S) = Plain(Regions[Result].Name)) then
      Exit;
  Result := -1;
end;

procedure SplitPhone(const Phone, Country: string; out CountryDigits, National, Trunk: string);
var
  Digits: string;
  I, Home: integer;
  Abroad: boolean;
begin
  CountryDigits := '';
  National := '';
  Trunk := '';
  Digits := StringReplace(Trim(Phone), '(0)', '', []);
  Abroad := StartsStr('+', Digits) or StartsStr('00', Digits);
  Digits := DigitsOf(Digits);
  Home := CountryIndex(Country);
  if Abroad then
  begin
    if StartsStr('00', Trim(Phone)) then
      Delete(Digits, 1, 2);
    if (Home < 0) or not StartsStr(Countries[Home].Dial, Digits) then
    begin
      // no country's digits are the start of another's
      Home := -1;
      for I := High(Countries) downto 0 do
        if StartsStr(Countries[I].Dial, Digits) then
          Home := I;
    end;
    if Home < 0 then
      Exit;
    Delete(Digits, 1, Length(Countries[Home].Dial));
  end
  else
  begin
    if Home < 0 then
      Exit;
    if (Countries[Home].Dial = '1') and (Length(Digits) = 11) and StartsStr('1', Digits) then
      Delete(Digits, 1, 1);
    if (Countries[Home].Trunk <> '') and StartsStr(Countries[Home].Trunk, Digits) then
      Delete(Digits, 1, Length(Countries[Home].Trunk));
  end;
  if (Digits = '') or ((Countries[Home].Dial = '1') and (Length(Digits) <> 10)) then
    Exit;
  CountryDigits := Countries[Home].Dial;
  National := Digits;
  Trunk := Countries[Home].Trunk;
end;

// The choice that is one of these, the first of them before the others. Codes
// of two letters have to be in capitals. -1 for none, or more than one.
function FindChoice(const Choices: array of string; const Wanted: array of string): integer;
var
  W, Piece: string;
  I, Found: integer;

  function Fits(const Text: string): boolean;
  begin
    if Length(W) = 2 then
      Result := Trim(Text) = W
    else
      Result := (Trim(Text) <> '') and (Plain(Text) = Plain(W));
  end;

begin
  for W in Wanted do
  begin
    if Trim(W) = '' then
      Continue;
    for I := 0 to High(Choices) do
      if Fits(Choices[I]) then
        Exit(I);
    // "FL - Florida", "Germany (+49)"
    Found := -1;
    for I := 0 to High(Choices) do
      for Piece in StringReplace(Choices[I], ' - ', '|', [rfReplaceAll]).Split(['|', '(', ')', '/', ',', ':']) do
        if Fits(Piece) then
        begin
          if (Found >= 0) and (Found <> I) then
            Exit(-1);
          Found := I;
        end;
    if Found >= 0 then
      Exit(Found);
  end;
  Result := -1;
end;

function ReadDate(const Value: string; out Year, Month, Day: integer): boolean;
begin
  Year := StrToIntDef(Copy(Value, 1, 4), 0);
  Month := StrToIntDef(Copy(Value, 6, 2), 0);
  Day := StrToIntDef(Copy(Value, 9, 2), 0);
  Result := ((Length(Value) = 7) or (Length(Value) = 10)) and (Value[5] = '-') and (Year >= 1000) and (Month in [1..12]);
end;

// Nothing in it may end the line or leave the box.
function OneLine(const S: string): string;
var
  C: char;
begin
  Result := '';
  for C in StringReplace(Trim(S), #13#10, ', ', [rfReplaceAll]) do
    if C in [#10, #13] then
      Result := Result + ', '
    else if C < ' ' then
      Result := Result + ' '
    else if C <> #127 then
      Result := Result + C;
end;

function CharsIn(const S: string): integer;
var
  C: char;
begin
  Result := 0;
  for C in S do
    if not (C in [#$80..#$BF]) then
      Inc(Result);
end;

type

  { TFormText }

  // The text for one box. Choice is set with it for a drop-down.
  TFormText = record
    Text: string;
    Choice: integer;
  end;

function ValueFor(const Boxes: TFormBoxes; const Meanings: TFormMeanings; Index: integer; Entry: TVaultEntry): TFormText;
var
  Box: TFormBox;
  Field: TFormField;

  function FormHas(Other: TFormField): boolean;
  var
    I: integer;
  begin
    for I := 0 to High(Boxes) do
      if (Meanings[I].Field = Other) and (Meanings[I].Section = Meanings[Index].Section) and not Boxes[I].Hidden and Together(Boxes[Index], Boxes[I]) then
        Exit(True);
    Result := False;
  end;

  // '' when it is too long, as the end would be missing.
  function Fit(const Values: array of string): string;
  var
    V: string;
  begin
    for V in Values do
    begin
      Result := OneLine(V);
      if (Result <> '') and ((Box.MaxLength = 0) or (CharsIn(Result) <= Box.MaxLength)) then
        Exit;
    end;
    Result := '';
  end;

  procedure Choose(At: integer);
  begin
    Result.Choice := At;
    if At >= 0 then
      Result.Text := Box.Choices[At];
  end;

  procedure MonthText(Month: integer);
  var
    I: integer;
  begin
    if Box.Kind = bkChoice then
    begin
      for I := 0 to High(Box.Choices) do
        if MonthOf(Box.Choices[I]) = Month then
        begin
          Choose(I);
          Exit;
        end;
    end
    else
      Result.Text := Fit([Format('%.2d', [Month])]);
  end;

  procedure YearText(Year: integer);
  var
    I: integer;
    Hint: string;
  begin
    if Box.Kind = bkChoice then
    begin
      Choose(FindChoice(Box.Choices, [IntToStr(Year)]));
      if (Result.Choice < 0) and (Field = ffExpiryYear) then
        for I := 0 to High(Box.Choices) do
          if Trim(Box.Choices[I]) = Format('%.2d', [Year mod 100]) then
            Choose(I);
      Exit;
    end;
    Hint := Plain(Box.Name + ' | ' + Box.Hint);
    if (Field = ffExpiryYear) and (InRange(Box.MaxLength, 2, 3) or Has(Hint, ['yy', 'jj', 'aa'])) then
      Result.Text := Fit([Format('%.2d', [Year mod 100])])
    else
      Result.Text := Fit([IntToStr(Year)]);
  end;

  procedure ExpiryText(Year, Month: integer);
  var
    Pattern: TDatePattern;
    Hint: string;
    I: integer;
  begin
    if Box.Kind = bkChoice then
    begin
      for I := 0 to High(Box.Choices) do
        if AnsiMatchStr(StringReplace(Box.Choices[I], ' ', '', [rfReplaceAll]), [Format('%.2d/%.2d', [Month, Year mod 100]), Format('%.2d/%d', [Month, Year])]) then
          Choose(I);
      Exit;
    end;
    // the browser has boxes of its own for these
    if AnsiMatchText(Box.InputType, ['month', 'date']) then
      Exit;
    for Hint in [Box.Hint, Box.Name] do
    begin
      Pattern := PatternIn(Hint);
      if (Length(Pattern) = 2) and HasPart(Pattern, dpMonth) and HasPart(Pattern, dpYear) then
      begin
        Result.Text := Fit([ByPattern(Pattern, Year, Month, 0)]);
        if Result.Text <> '' then
          Exit;
      end;
    end;
    case Box.MaxLength of
      4: Result.Text := Format('%.2d%.2d', [Month, Year mod 100]);
      6: Result.Text := Format('%.2d%d', [Month, Year]);
      7: Result.Text := Format('%.2d/%d', [Month, Year]);
      else
        Result.Text := Fit([Format('%.2d/%.2d', [Month, Year mod 100])]);
    end;
  end;

  procedure BirthdayText(Year, Month, Day: integer);
  var
    Pattern: TDatePattern;
    Hint: string;
  begin
    if AnsiMatchText(Box.InputType, ['month', 'date']) then
      Exit;
    // without a word on the order, 04/03 is wrong as often as right
    for Hint in [Box.Hint, Box.Name] do
    begin
      Pattern := PatternIn(Hint);
      if (Length(Pattern) = 3) and HasPart(Pattern, dpDay) and HasPart(Pattern, dpMonth) and HasPart(Pattern, dpYear) then
        Result.Text := Fit([ByPattern(Pattern, Year, Month, Day)]);
      if Result.Text <> '' then
        Exit;
    end;
  end;

  procedure PhoneText;
  var
    Code, National, Trunk, Phone: string;
    I, Found, Home: integer;
    Want: TStringDynArray;
  begin
    Phone := OneLine(Entry[efPhone]);
    SplitPhone(Phone, Entry[efCountry], Code, National, Trunk);
    case Field of
      ffPhoneCountry:
      begin
        if Code = '' then
          Exit;
        if Box.Kind <> bkChoice then
        begin
          Result.Text := Fit(['+' + Code, Code]);
          Exit;
        end;
        Found := -1;
        Home := CountryIndex(Entry[efCountry]);
        for I := 0 to High(Box.Choices) do
          if AnsiMatchStr(Code, TStringDynArray(Trim(Plain(StringReplace(Box.Choices[I], '-', '', [rfReplaceAll]))).Split([' ']))) then
          begin
            // several countries share +1
            if (Home >= 0) and (Countries[Home].Dial = Code) then
            begin
              Want := TStringDynArray((Countries[Home].Code + '|' + Countries[Home].Names).Split(['|']));
              if FindChoice([Box.Choices[I]], Want) = 0 then
              begin
                Choose(I);
                Exit;
              end;
            end;
            if Found >= 0 then
              Found := MaxInt
            else
              Found := I;
          end;
        if (Found >= 0) and (Found < MaxInt) then
          Choose(Found);
      end;
      ffPhoneNational:
        if National <> '' then
          Result.Text := Fit([Trunk + National]);
      ffPhoneArea, ffPhoneLocal, ffPhonePrefix, ffPhoneSuffix:
        // only there the area has a fixed number of digits
        if Code = '1' then
          case Field of
            ffPhoneArea: Result.Text := Fit([Copy(National, 1, 3)]);
            ffPhoneLocal: Result.Text := Fit([Copy(National, 4, 7)]);
            ffPhonePrefix: Result.Text := Fit([Copy(National, 4, 3)]);
            else
              Result.Text := Fit([Copy(National, 7, 4)]);
          end;
      else
        if FormHas(ffPhoneCountry) then
        begin
          if National <> '' then
            Result.Text := Fit([National]);
        end
        else if (Code <> '') and StartsStr('+', Trim(Box.Hint)) then
          Result.Text := Fit(['+' + Code + National])
        // forms in the US want its ten digits
        else if (Code = '1') and Has(Plain(Box.Name), ['phone', 'telephone', 'mobile', 'cell', 'number']) then
          Result.Text := Fit([National])
        else
          Result.Text := Fit([Phone, Trunk + National]);
    end;
  end;

  procedure RegionText;
  var
    At: integer;
    Wanted: array of string;
  begin
    At := RegionIndex(Entry[efRegion]);
    // the two letters mean something else in other countries
    if (At >= 0) and (CountryIndex(Entry[efCountry]) > 1) then
      At := -1;
    Wanted := [Entry[efRegion]];
    if At >= 0 then
      Wanted := [Entry[efRegion], Regions[At].Name, Regions[At].Code];
    if Box.Kind = bkChoice then
      Choose(FindChoice(Box.Choices, Wanted))
    else if (At >= 0) and InRange(Box.MaxLength, 2, 3) then
      Result.Text := Regions[At].Code
    else
      Result.Text := Fit(Wanted);
  end;

  procedure CountryText;
  var
    At: integer;
  begin
    At := CountryIndex(Entry[efCountry]);
    if Box.Kind = bkChoice then
    begin
      Choose(FindChoice(Box.Choices, [Entry[efCountry]]));
      if (Result.Choice < 0) and (At >= 0) then
        Choose(FindChoice(Box.Choices, (Countries[At].Names + '|' + Countries[At].Code).Split(['|'])));
    end
    else if (At >= 0) and (Box.MaxLength = 2) then
      Result.Text := Countries[At].Code
    else if (At >= 0) and (Length(Trim(Entry[efCountry])) = 2) then
      Result.Text := Fit([Countries[At].Names.Split(['|'])[0]])
    else
      Result.Text := Fit([Entry[efCountry]]);
  end;

  // The number of the house is at the end of the line, or at its start.
  procedure SplitStreet(out Street, House: string);
  var
    S: string;
    I: integer;
  begin
    S := OneLine(Entry[efStreet]);
    Street := S;
    House := '';
    I := Length(S);
    while (I > 0) and (S[I] <> ' ') do
      Dec(I);
    // "12 a"
    if (I > 1) and (Length(S) - I = 1) and (S[Length(S)] in ['a'..'z', 'A'..'Z']) and (S[I - 1] in ['0'..'9']) then
    begin
      Dec(I);
      while (I > 0) and (S[I] <> ' ') do
        Dec(I);
    end;
    if (I > 0) and (S[I + 1] in ['0'..'9']) then
    begin
      House := Copy(S, I + 1);
      Street := Trim(Copy(S, 1, I));
      Exit;
    end;
    I := Pos(' ', S);
    if (I > 1) and (S[1] in ['0'..'9']) then
    begin
      House := DelChars(Copy(S, 1, I - 1), ',');
      Street := Trim(Copy(S, I));
    end;
  end;

  procedure StreetText;
  var
    Street, House: string;
  begin
    if Field = ffHouseNumber then
    begin
      SplitStreet(Street, House);
      Result.Text := Fit([House]);
      Exit;
    end;
    Street := Entry[efStreet];
    if FormHas(ffHouseNumber) then
    begin
      SplitStreet(Street, House);
      if House = '' then
        Street := Entry[efStreet];
    end;
    if (Entry[efStreet2] <> '') and not FormHas(ffStreet2) then
      Result.Text := Fit([Street + ', ' + Entry[efStreet2]])
    else
      Result.Text := Fit([Street]);
  end;

  procedure CardText;
  var
    Digits, First, Middle, Last: string;
    Year, Month, Day: integer;
  begin
    case Field of
      ffCardNumber:
      begin
        Digits := DigitsOf(Entry[efCardNumber]);
        if Meanings[Index].Part > 0 then
        begin
          if Length(Digits) = 16 then
            Result.Text := Copy(Digits, Meanings[Index].Part * 4 - 3, 4);
        end
        else
          Result.Text := Fit([Digits]);
      end;
      ffCardCode: Result.Text := Fit([DigitsOf(Entry[efCardCode])]);
      ffCardHolder: Result.Text := Fit([Entry[efHolder]]);
      ffCardFirstName, ffCardLastName:
      begin
        SplitName(Entry[efHolder], First, Middle, Last);
        if Field = ffCardLastName then
          Result.Text := Fit([Last])
        else
          Result.Text := Fit([First]);
      end;
      else
        if ReadDate(Entry[efExpiry], Year, Month, Day) then
          case Field of
            ffExpiryMonth: MonthText(Month);
            ffExpiryYear: YearText(Year);
            else
              ExpiryText(Year, Month);
          end;
    end;
  end;

  procedure PersonText;
  var
    Year, Month, Day, I: integer;
  begin
    case Field of
      ffFullName: Result.Text := Fit([JoinName(Entry[efFirstName], Entry[efMiddleName], Entry[efLastName]), JoinName(Entry[efFirstName], '', Entry[efLastName])]);
      ffFirstName: Result.Text := Fit([Entry[efFirstName]]);
      ffMiddleName: if (Box.MaxLength = 1) and (Entry[efMiddleName] > '') and (Entry[efMiddleName][1] < #$80) then
          Result.Text := Copy(Entry[efMiddleName], 1, 1)
        else
          Result.Text := Fit([Entry[efMiddleName]]);
      ffLastName: Result.Text := Fit([Entry[efLastName]]);
      ffCompany: Result.Text := Fit([Entry[efCompany]]);
      ffEmail: Result.Text := Fit([Entry[efEmail]]);
      ffPhone..ffPhoneSuffix: PhoneText;
      ffStreet, ffHouseNumber: StreetText;
      ffStreet2: Result.Text := Fit([Entry[efStreet2]]);
      ffCity: if Box.Kind = bkChoice then
          Choose(FindChoice(Box.Choices, [Entry[efCity]]))
        else
          Result.Text := Fit([Entry[efCity]]);
      ffRegion: RegionText;
      ffPostCode: if (Pos('-', Entry[efPostCode]) = 6) then   // 33101-1234
          Result.Text := Fit([Entry[efPostCode], Copy(Entry[efPostCode], 1, 5)])
        else
          Result.Text := Fit([Entry[efPostCode]]);
      ffCountry: CountryText;
      else
        if ReadDate(Entry[efBirthday], Year, Month, Day) and (Day in [1..31]) then
          case Field of
            ffBirthMonth: MonthText(Month);
            ffBirthYear: YearText(Year);
            ffBirthDayOfMonth: if Box.Kind = bkChoice then
              begin
                for I := High(Box.Choices) downto 0 do
                  if NumberOf(Box.Choices[I]) = Day then
                    Choose(I);
              end
              else
                Result.Text := Fit([Format('%.2d', [Day])]);
            else
              BirthdayText(Year, Month, Day);
          end;
    end;
  end;

begin
  Result.Text := '';
  Result.Choice := -1;
  Box := Boxes[Index];
  Field := Meanings[Index].Field;
  if (Field in CardBoxes) and (Entry.Kind = ekCard) then
    CardText
  else if (Field in PersonBoxes) and (Entry.Kind = ekPerson) then
    PersonText;
end;

function TextFor(const Boxes: TFormBoxes; const Meanings: TFormMeanings; Index: integer; Entry: TVaultEntry): string;
begin
  Result := ValueFor(Boxes, Meanings, Index, Entry).Text;
end;

// ---- filling ----

function FieldsOf(Kind: TEntryKind): TFormFieldSet;
begin
  case Kind of
    ekCard: Result := CardBoxes;
    ekPerson: Result := PersonBoxes;
    else
      Result := [];
  end;
end;

function IsEncrypted(const URL: string): boolean;
begin
  Result := StartsText('https://', Trim(URL)) and (HostOf(URL) <> '');
end;

// Whether a box is of the same form as the one the user is in. An address goes
// into one section of one form, a card also into the frames beside it.
function Belongs(const Boxes: TFormBoxes; const Meanings: TFormMeanings; Here, Index: integer): boolean;
begin
  Result := Together(Boxes[Here], Boxes[Index]);
  if Result and (Meanings[Here].Field in PersonBoxes) then
    Result := (Boxes[Here].Frame = Boxes[Index].Frame) and (Meanings[Here].Section = Meanings[Index].Section);
end;

function PlanFill(const Boxes: TFormBoxes; const Meanings: TFormMeanings; Here: integer; Entry: TVaultEntry; const Options: TFillOptions): TFillSteps;
var
  I: integer;
  Step: TFillStep;
  Value: TFormText;
  Fields: TFormFieldSet;
  HereHost: string;
begin
  Result := nil;
  if (Here < 0) or (Here > High(Boxes)) or (Length(Meanings) <> Length(Boxes)) then
    Exit;
  Fields := FieldsOf(Entry.Kind);
  // at a box for something else there is nothing to pick this entry for
  if not (Meanings[Here].Field in Fields) then
    Exit;
  HereHost := HostOf(Boxes[Here].URL);
  for I := 0 to High(Boxes) do
  begin
    if not (Meanings[I].Field in Fields) or not Belongs(Boxes, Meanings, Here, I) then
      Continue;
    Step := Default(TFillStep);
    Step.Box := I;
    Step.Field := Meanings[I].Field;
    Step.Choice := -1;
    if Boxes[I].Hidden then
      Step.Skip := srHidden
    else if (Entry.Kind = ekCard) and not (IsEncrypted(Boxes[I].URL) and IsEncrypted(Boxes[I].TopURL)) then
      Step.Skip := srNotEncrypted
    else if (HereHost = '') or ((HostOf(Boxes[I].URL) <> HereHost) and not AnsiMatchStr(HostOf(Boxes[I].URL), Options.Hosts)) then
      Step.Skip := srOtherSite
    else if (Step.Field in SecretBoxes) and not Meanings[I].Sure then
      Step.Skip := srUnsure
    else if Boxes[I].ReadOnly then
      Step.Skip := srReadOnly
    else if Boxes[I].Filled and not Options.Overwrite then
      Step.Skip := srNotEmpty
    else
    begin
      Value := ValueFor(Boxes, Meanings, I, Entry);
      Step.Text := Value.Text;
      Step.Choice := Value.Choice;
      if Step.Text = '' then
        Step.Skip := srNoValue;
    end;
    Insert(Step, Result, Length(Result));
  end;
end;

function OtherHosts(const Boxes: TFormBoxes; const Meanings: TFormMeanings; Here: integer; Kind: TEntryKind): TStringDynArray;
var
  I: integer;
  Host: string;
begin
  Result := nil;
  if (Here < 0) or (Here > High(Boxes)) then
    Exit;
  for I := 0 to High(Boxes) do
  begin
    Host := HostOf(Boxes[I].URL);
    if (Meanings[I].Field in FieldsOf(Kind)) and Belongs(Boxes, Meanings, Here, I) and not Boxes[I].Hidden and (Host <> '') and
      (Host <> HostOf(Boxes[Here].URL)) and not AnsiMatchStr(Host, Result) then
      Insert(Host, Result, Length(Result));
  end;
end;

const
  // a box to type in is never smaller
  LeastSize = 8;

function CanBeSeen(const Place, Page: TRect): boolean;
begin
  // Up and down a page can be scrolled, so that is looked at again when the
  // box has the focus.
  Result := (Place.Width >= LeastSize) and (Place.Height >= LeastSize) and (Place.Right > Page.Left) and (Place.Left < Page.Right);
end;

function InSight(const Place, Page: TRect): boolean;
begin
  Result := CanBeSeen(Place, Page) and Page.Contains(Place.CenterPoint);
end;

function ReportedPlace(X, Y, W, H: double): TRect;
const
  // a long page scrolled far away is still within this
  Most = 100000000;
begin
  Result := Rect(0, 0, 0, 0);
  // written so that a value that is no number fails too
  if (Abs(X) <= Most) and (Abs(Y) <= Most) and (W >= 0) and (W <= Most) and (H >= 0) and (H <= Most) then
    Result := Bounds(Round(X), Round(Y), Round(W), Round(H));
end;

end.
