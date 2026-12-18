import os
import json
L=list
def row(s): return list(s)
latin_sym1=[["@","#","$","%","&","*","-","+","(",")"],["!","\"","'",":",";","/","?",",",".","_"],["~","`","…","¿","¡","«","»","‰"]]
def eu_sym1(cur,last):
    return [["@","#",cur,"%","&","*","-","+","(",")"],["!","\"","'",":",";","/","?",",",".","_"],last]
langs=[
 dict(id="english",name="English",code="EN",native="western",shift=True,diacritics=False,letters="ABC",checker="en_US",
  rows=[row("qwertyuiop"),row("asdfghjkl"),row("zxcvbnm")],
  alts={"a":L("àáâäæãåā"),"e":L("èéêëē"),"i":L("ìíîïī"),"o":L("òóôöõøœ"),"u":L("ùúûüū"),"c":["ç"],"n":["ñ"],"s":["ß"],"y":["ÿ"]},
  punct=[".",",","?","!","'","\"",":",";","-","(",")","@","…"],symbols=latin_sym1),
 dict(id="arabic",name="العربية",code="AR",native="arabicIndic",shift=False,diacritics=True,letters="أ ب",checker="ar",
  rows=[L("ضصثقفغعهخحج"),L("شسيبلاتنمكة"),L("ءظطذدزروى")],   # ء back on the board (13 Dec)
  alts={"ا":["أ","إ","آ","ٱ"],"ي":["ئ","ى"],"و":["ؤ"],"ه":["ة"],"ء":["ئ","ؤ","أ","إ"],"ى":["ئ","ي"],"ل":["لا","لأ","لإ","لآ"],"ك":["گ"],"ف":["ڤ"],"ج":["چ"],"ب":["پ"]},
  punct=[".","،","؟","!",":","؛","\"","'","-","(",")","«","»","…"],
  symbols=[["!","؟","،","؛",":",".","\"","'","(",")"],["@","#","٪","&","*","-","+","=","/","_"],["«","»","…","ـ","﷼","~","٫","٬"]]),
 dict(id="persian",name="فارسی",code="FA",native="persian",shift=False,diacritics=True,letters="ا ب",checker="fa",
  rows=[L("ضصثقفغعهخحج"),L("شسیبلاتنمکگ"),L("ظطزرذدپوچژ")],
  alts={"ا":["آ","أ","إ"],"ی":["ئ","ي"],"و":["ؤ"],"ه":["ۀ","ة"],"ک":["ك"],"ء":["ئ","ؤ","أ"]},
  punct=[".","،","؟","!",":","؛","«","»","(",")","-","…"],
  symbols=[["!","؟","،","؛",":",".","«","»","(",")"],["@","#","٪","&","*","-","+","=","/","_"],["ء","…","ـ","﷼","~","٫","٬","\""]]),
 dict(id="urdu",name="اردو",code="UR",native="persian",shift=False,diacritics=True,letters="ا ب",checker="ur",
  rows=[L("طصھدٹپتبجح"),L("مورنلہاکی"),L("قفےسشغع")],
  alts={"ت":["ث"],"د":["ذ","ڈ"],"ر":["ڑ","ز","ژ"],"ج":["چ"],"ح":["خ"],"ک":["گ"],"ن":["ں"],"ص":["ض"],"ط":["ظ"],"ی":["ئ","ي"],"ہ":["ۃ","ۂ","ة"],"ا":["آ","أ","ء"],"ے":["ۓ"],"و":["ؤ"],"ع":["ء"]},
  punct=["۔","،","؟","!",":","؛","\"","'","(",")","-","…"],
  symbols=[["!","؟","،","؛",":","۔","\"","'","(",")"],["@","#","٪","&","*","-","+","=","/","_"],["«","»","…","ـ","₨","~","٫","٬"]]),
 dict(id="hindi",name="हिन्दी",code="HI",native="devanagari",shift=True,diacritics=False,letters="क ख",checker="hi",
  rows=[L("ौैाीूबहगदजड"),L("ोे्िुपरकतचट"),L("ंमनवलसय")],
  shiftRows=[L("औऐआईऊभङघधझढ"),L("ओएअइउफऱखथछठ"),L("ँणञॉळशष")],
  alts={"क":["क्ष","क़"],"ज":["ज्ञ","ज़"],"त":["त्र"],"श":["श्र"],"र":["ऋ","ृ"],"ड":["ड़"],"ढ":["ढ़"],"फ":["फ़"],"ग":["ग़"],"ख":["ख़"]},
  punct=["।","॥",",","?","!",".",":","-","(",")","…"],
  symbols=[["!","?","।","॥",":",".","\"","'","(",")"],["@","#","₹","%","&","*","-","+","=","/"],["_","…","ॐ","~","₨","«","»","‰"]]),
 dict(id="french",name="Français",code="FR",native="western",shift=True,diacritics=False,letters="ABC",checker="fr_FR",
  rows=[row("azertyuiop"),row("qsdfghjklm"),["w","x","c","v","b","n","'"]],
  alts={"a":L("àâæáä"),"e":L("éèêë"),"i":L("îï"),"o":L("ôœö"),"u":L("ùûü"),"c":["ç"],"y":["ÿ"],"'":["’","«","»"]},
  punct=[".",",","?","!","'",":",";","«","»","-","(",")","…"],symbols=eu_sym1("€",["«","»","…","~","`","¿","¡","‰"])),
 dict(id="spanish",name="Español",code="ES",native="western",shift=True,diacritics=False,letters="ABC",checker="es_ES",
  rows=[row("qwertyuiop"),row("asdfghjklñ"),row("zxcvbnm")],
  alts={"a":L("áàä"),"e":L("éèë"),"i":L("íï"),"o":L("óò"),"u":L("úü"),"n":["ñ"],"c":["ç"]},
  punct=[".",",","?","¿","!","¡","'","\"",":",";","-","(",")"],symbols=eu_sym1("€",["¿","¡","«","»","…","~","`","‰"])),
 dict(id="portuguese",name="Português",code="PT",native="western",shift=True,diacritics=False,letters="ABC",checker="pt_PT",
  rows=[row("qwertyuiop"),row("asdfghjklç"),row("zxcvbnm")],
  alts={"a":L("ãáàâ"),"e":L("éê"),"i":["í"],"o":L("õóô"),"u":L("úü"),"c":["ç"]},
  punct=[".",",","?","!","'","\"",":",";","-","(",")","…"],symbols=eu_sym1("€",["«","»","…","~","`","º","ª","‰"])),
 dict(id="german",name="Deutsch",code="DE",native="western",shift=True,diacritics=False,letters="ABC",checker="de_DE",
  rows=[row("qwertzuiopü"),row("asdfghjklöä"),row("yxcvbnm")],
  alts={"a":L("äàá"),"o":L("öó"),"u":L("üú"),"s":["ß"],"e":L("éè")},
  punct=[".",",","?","!","'","\"",":",";","-","„","“","(",")"],symbols=eu_sym1("€",["„","“","…","~","`","§","°","‰"])),
 dict(id="italian",name="Italiano",code="IT",native="western",shift=True,diacritics=False,letters="ABC",checker="it_IT",
  rows=[row("qwertyuiop"),row("asdfghjkl"),row("zxcvbnm")],
  alts={"a":L("àá"),"e":L("èé"),"i":L("ìí"),"o":L("òó"),"u":L("ùú")},
  punct=[".",",","?","!","'","\"",":",";","-","(",")","…"],symbols=eu_sym1("€",["«","»","…","~","`","°","§","‰"])),
 dict(id="turkish",name="Türkçe",code="TR",native="western",shift=True,diacritics=False,letters="ABC",checker="tr_TR",upperLocale="tr",
  rows=[L("qwertyuıopğü"),L("asdfghjklşi"),L("zxcvbnmöç")],
  alts={"a":["â"],"i":["î"],"u":["û"],"o":["ö"],"c":["ç"],"g":["ğ"],"s":["ş"]},
  punct=[".",",","?","!","'","\"",":",";","-","(",")","…"],symbols=eu_sym1("₺",["«","»","…","~","`","€","°","‰"])),
 dict(id="russian",name="Русский",code="RU",native="western",shift=True,diacritics=False,letters="АБВ",checker="ru_RU",
  rows=[L("йцукенгшщзх"),L("фывапролджэ"),L("ячсмитьбю")],
  alts={"е":["ё"],"ь":["ъ"]},
  punct=[".",",","?","!","«","»","-",":",";","(",")","\"","…"],symbols=eu_sym1("₽",["«","»","…","~","`","№","€","‰"])),
 dict(id="greek",name="Ελληνικά",code="EL",native="western",shift=True,diacritics=False,letters="ΑΒΓ",checker="el_GR",
  rows=[L(";ςερτυθιοπ"),L("ασδφγηξκλ"),L("ζχψωβνμ")],
  alts={"α":["ά"],"ε":["έ"],"η":["ή"],"ι":["ί","ϊ","ΐ"],"ο":["ό"],"υ":["ύ","ϋ","ΰ"],"ω":["ώ"],"σ":["ς"]},
  punct=[".",",",";","!","·","'",":","\"","-","(",")","«","»"],
  symbols=[["@","#","€","%","&","*","-","+","(",")"],["!","\"","'",":",";","/","·",",",".","_"],["«","»","…","~","`","΄","¨","‰"]]),
]
# One symbols page for every language (no currency signs here; page 2 has them, without ﷼).
# Row 1 = computer-keyboard order, each symbol under its digit (Shift+1 … Shift+0).
COMMON_SYMBOLS=[["!","@","#","$","%","^","&","*","(",")"],
                ["-","+","=","/","\"","'",":",";","?","_"],
                ["،","؟","؛","«","»","…","~","٪"]]
for l in langs:
    l["symbols"]=COMMON_SYMBOLS
# Long-press punctuation: the 8 most used per language (2 rows of 4); the rest is on the symbols page.
PUNCT=json.load(open(os.path.join(os.path.dirname(os.path.abspath(__file__)), 'punct_v2.json')))
for l in langs:
    l["punct"]=PUNCT[l["id"]]
for l in langs:
    l.setdefault("shiftRows",None); l.setdefault("upperLocale",None)
    assert len(l["symbols"])==3, l["id"]
json.dump(langs,open(os.path.join(os.path.dirname(os.path.abspath(__file__)), '..', '..', 'Shared', 'languages.json'),'w'),ensure_ascii=False,separators=(',',':'))
print([ (l['id'], [len(r) for r in l['rows']]) for l in langs])
