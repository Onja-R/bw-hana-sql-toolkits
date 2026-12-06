## **REGEX**

### **SAP BW**

#### But : Normaliser les champs (/BIC/).

##### Find and replace type

```powershell
^([A-Z0-9_/]+)\s+type.*$
```
 
```powershell
\1
```

##### Lowercase all

```powershell
(/bic/\w+)
```
 
```powershell
"\U$1"
```

##### No lowercase

```powershell
^(/BIC/.*)$
```
 
```powershell
"\1"
```

##### Ajouter aliasses

```powershell
^([^/\r\n][^\r\n]*)$
```
 
```powershell
a.\1 as \1,
```
Autre
```powershell
^(/BIC/[^\r\n]+)$
```
 
```powershell
a."\1" as "\1",
```

### How to (regex remplacement) :

1.  Ouvrir le remplacement (Ctrl + H).
2.  Activer le mode regex.
3.  Coller “Recherche” puis “Remplacement”.
4.  Lancer “Remplacer tout”.

#### Étape 1 — Enlever les guillemets + passer en minuscule (non numériques)

```powershell
"([A-Za-z_][A-Za-z0-9_]*)"
```
 
```powershell
\L\1\E
```

#### Étape 2 — Nettoyer les cas avec virgule

```powershell
"([A-Za-z_][A-Za-z0-9_]*)",
```
 
```powershell
\L\1\E,
```

### **SQL**

#### But : Ajouter les alias pour chaque champ

```powershell
(a\.("[^"]+?"|\w+))\s+=\s+b\.
```
 
```powershell
$1 = b.$2
```
Autre
```powershell
a\.(("[^"] +?"|\w+))
```
 
```powershell
(a.$1 - b.$1) $1
```

#### But : Met en majuscules tous les champs "/BIC/"

```powershell
(/BIC/\w+)
```
 Sans guillemets
```powershell
\U$1
```
 Avec guillemets
```powershell
"\U$1"
```

#### But : Met en majuscules tous les mots entre ''

```powershell
'([^']*)'
```
 
```rust
'\U$1\E'
```

#### But : Met en majuscules tous les premiers mots après .

```powershell
\.([a-zA-Z]+)
```
 
```powershell
.\U$1
```

#### But : Met en majuscules tous les mots-clés SQL.

How to (OneNote / regex remplacement) :

1.  Ouvrir le remplacement (Ctrl + H).
2.  Activer le mode regex.
3.  Coller l’expression en “Rechercher”.
4.  Coller \\U$1 en “Remplacer”.
5.  Lancer “Remplacer tout”.

Rechercher

```powershell
\b(select|from|where|insert|desc|into|values|substring|count|first_value|lower|update|sum|set|delete|merge|using|on|join|
inner|left|right|full|outer|cross|as|distinct|group|by|order|having|limit|offset|union|all|exists|in|between|like|is|null|
not|and|or|case|when|then|else|end|create|alter|drop|truncate|table|view|index|sequence|procedure|function|trigger|
database|schema|column|primary|key|foreign|references|constraint|default|check|grant|revoke|commit|rollback|savepoint|
call|with|recursive|over|partition|rank|dense_rank|row_number|coalesce|ifnull|nullif|cast|convert|session_user|
current_user|current_schema|current_timestamp|sysdate|add|before|after|begin|declare|cursor|for|loop|while|do|if|elseif|
elsif|return|returns|out|inout|exit|continue|signal|replace|concat|ltrim|upper|language|lpad|sqlscript|sql|security|round|
trim|lead|current_date|execute|invoker|immediate|avg|nvarchar|integer|convert_currency|amount|source_unit|conversion_type|
target_unit|reference_date|client|resignal)\b
```

```powershell
\U$1
```

Rechercher

```powershell
\b(SELECT|FROM|WHERE|INSERT|DESC|INTO|VALUES|SUBSTRING|COUNT|FIRST_VALUE|LOWER|UPDATE|SUM|SET|DELETE|MERGE|USING|ON|JOIN|
INNER|LEFT|RIGHT|FULL|OUTER|CROSS|AS|DISTINCT|GROUP|BY|ORDER|HAVING|LIMIT|OFFSET|UNION|ALL|EXISTS|IN|BETWEEN|LIKE|IS|NULL|
NOT|AND|OR|CASE|WHEN|THEN|ELSE|END|CREATE|ALTER|DROP|TRUNCATE|TABLE|VIEW|INDEX|SEQUENCE|PROCEDURE|FUNCTION|TRIGGER|
DATABASE|SCHEMA|COLUMN|PRIMARY|KEY|FOREIGN|REFERENCES|CONSTRAINT|DEFAULT|CHECK|GRANT|REVOKE|COMMIT|ROLLBACK|SAVEPOINT|
CALL|WITH|RECURSIVE|OVER|PARTITION|RANK|DENSE_RANK|ROW_NUMBER|COALESCE|IFNULL|NULLIF|CAST|CONVERT|SESSION_USER|
CURRENT_USER|CURRENT_SCHEMA|CURRENT_TIMESTAMP|SYSDATE|ADD|BEFORE|AFTER|BEGIN|DECLARE|CURSOR|FOR|LOOP|WHILE|DO|IF|ELSEIF|
ELSIF|RETURN|RETURNS|OUT|INOUT|EXIT|CONTINUE|SIGNAL|REPLACE|CONCAT|LTRIM|UPPER|LANGUAGE|LPAD|SQLSCRIPT|SQL|SECURITY|ROUND|
TRIM|LEAD|CURRENT_DATE|EXECUTE|INVOKER|IMMEDIATE|AVG|NVARCHAR|INTEGER|CONVERT_CURRENCY|AMOUNT|SOURCE_UNIT|CONVERSION_TYPE|
TARGET_UNIT|REFERENCE_DATE|CLIENT|RESIGNAL)\b
```

```powershell
\L$1
```

#### But : Duplique chaque colonne entre guillemets pour générer une différence a - b avec alias identique.

How to (remplacement regex) :

1.  Ouvrir le remplacement (Ctrl + H).
2.  Activer le mode regex.
3.  Coller l’expression en “Rechercher”.
4.  Coller le remplacement ci-dessous.
5.  Lancer “Remplacer tout”.

Rechercher

```powershell
"([^"]+)"
```

Remplacer 

```powershell
a."\1" - b."\1" AS "\1"
```

#### But : Automatiser la normalisation de champs et formats (SAP/BW context).

How to (regex remplacement) :

1.  Ouvrir le remplacement (Ctrl + H).
2.  Activer le mode regex.
3.  Coller l’expression en “Rechercher”.
4.  Coller l’expression en “Remplacer”.
5.  Lancer “Remplacer tout”.
6.  Garder le nom du champ avant type

```powershell
^\s*([^ ]+)\s+type.*$
```
 
```powershell
\1
```

2.  Mettre en minuscule les lignes NON /BIC/

```powershell
^(?!/BIC/)(.+)$
```
 
```powershell
\L\1
```

3.  Ajouter des guillemets aux lignes /BIC/

```powershell
^(/BIC/.*)$
```
 
```powershell
"\1"
```

4.  Combiner : minuscule NON /BIC/ + guillemets sur /BIC/

```powershell
^(\/BIC\/.*)|(.+)$
```
 
```powershell
1"\1":\L\2)
```

#### But : Met en majuscules tous les mots entre ' '

How to (OneNote / regex remplacement) :

1.  Ouvrir le remplacement (Ctrl + H).
2.  Activer le mode regex.
3.  Coller l’expression en “Rechercher”.
4.  Coller \\U$1 en “Remplacer”.
5.  Lancer “Remplacer tout”.

```rust
Regex (recherche) : '([^']*)'
Remplacement : \U'\1'
```

#### Notepad++ – Ajouter ou cibler la fin de chaque ligne (Regex)

Objectif

Sélectionner ou ajouter du texte à la fin de chaque ligne, quelle que soit sa longueur.  
Méthode (Recherche / Remplacement avec regex)

Étapes

1.  Ouvrir la fenêtre : Ctrl + H
2.  Choisir le mode : Expression régulière
3.  Renseigner les champs : Rechercher : $

Remplacer par :

*   vide → pour cibler uniquement la fin de ligne
*   ou le texte souhaité (ex : ; , etc.)

1.  Cliquer sur :  
    Remplacer tout

Explication

*   $ représente la fin de ligne en expression régulière
*   Cela permet de traiter toutes les lignes, même si elles ont des longueurs différentes

Exemple  
Avant :

```powershell
ligne1
ligne2
ligne3
```

Remplacer $ par ; donne :

```powershell
ligne1;
ligne2;
ligne3;
```

Astuces pratiques

##### Ajouter une virgule :

Remplacer par ,

##### Ajouter un point-virgule :

Remplacer par ;

##### Ajouter un guillemet :

Remplacer par "

##### Ajouter du texte (exemple type SQL) :

Remplacer par ','

Cas d’usage

*   Préparation de requêtes SQL (SELECT, IN, etc.)
*   Formatage de fichiers export SAP / BW
*   Transformation en CSV
*   Préparation de données pour scripts