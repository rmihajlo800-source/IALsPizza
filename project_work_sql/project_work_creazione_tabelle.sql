/* ============================================================================
   IAL's Pizza – Creazione del database
   ============================================================================ */

IF DB_ID(N'IALsPizza') IS NULL
    CREATE DATABASE IALsPizza;
GO

USE IALsPizza;
GO

/* ============================================================================
   Tabelle
   ============================================================================ */

-- Categorie dei prodotti. "personalizzabile" indica se i prodotti ammettono
-- personalizzazioni (solo le pizze)
CREATE TABLE categorie (
    id_categoria      INT IDENTITY(1,1) NOT NULL,
    nome              NVARCHAR(50)      NOT NULL,
    personalizzabile  BIT               NOT NULL
        CONSTRAINT DF_categorie_personalizzabile DEFAULT (0),
    CONSTRAINT PK_categorie      PRIMARY KEY (id_categoria),
    CONSTRAINT UQ_categorie_nome UNIQUE (nome)
);
GO

-- Menù 
-- "attivo" = 0 nasconde il prodotto dai nuovi ordini ma lo mantiene nello storico
CREATE TABLE prodotti (
    id_prodotto   INT IDENTITY(1,1) NOT NULL,
    id_categoria  INT               NOT NULL,
    nome          NVARCHAR(100)     NOT NULL,
    prezzo        DECIMAL(10,2)     NOT NULL,
    attivo        BIT               NOT NULL
        CONSTRAINT DF_prodotti_attivo DEFAULT (1),
    CONSTRAINT PK_prodotti            PRIMARY KEY (id_prodotto),
    CONSTRAINT FK_prodotti_categorie  FOREIGN KEY (id_categoria)
        REFERENCES categorie (id_categoria),
    CONSTRAINT UQ_prodotti_nome       UNIQUE (nome),
    CONSTRAINT CK_prodotti_prezzo     CHECK (prezzo >= 0)
);
GO

-- "importo_personalizzazione" è il costo di aggiunta e lo sconto di rimozione
-- "attivo" = 0: non più aggiungibile, ma resta nello storico
CREATE TABLE ingredienti (
    id_ingrediente            INT IDENTITY(1,1) NOT NULL,
    nome                      NVARCHAR(100)     NOT NULL,
    importo_personalizzazione DECIMAL(10,2)     NOT NULL,
    attivo                    BIT               NOT NULL
        CONSTRAINT DF_ingredienti_attivo DEFAULT (1),
    CONSTRAINT PK_ingredienti         PRIMARY KEY (id_ingrediente),
    CONSTRAINT UQ_ingredienti_nome    UNIQUE (nome),
    CONSTRAINT CK_ingredienti_importo CHECK (importo_personalizzazione >= 0)
);
GO

-- Composizione dei prodotti (molti-a-molti): contiene righe solo per le pizze
CREATE TABLE prodotti_ingredienti (
    id_prodotto     INT NOT NULL,
    id_ingrediente  INT NOT NULL,
    CONSTRAINT PK_prodotti_ingredienti PRIMARY KEY (id_prodotto, id_ingrediente),
    CONSTRAINT FK_pi_prodotti    FOREIGN KEY (id_prodotto)
        REFERENCES prodotti (id_prodotto),
    CONSTRAINT FK_pi_ingredienti FOREIGN KEY (id_ingrediente)
        REFERENCES ingredienti (id_ingrediente)
);
GO

-- "id_tavolo" non cambia mai, "numero" è l'etichetta visibile e può cambiare
-- Un tavolo disattivato deve essere 'disponibile': impedisce di disattivare
-- Un tavolo occupato o riservato e di riservare un tavolo disattivato
CREATE TABLE tavoli (
    id_tavolo  INT IDENTITY(1,1) NOT NULL,
    numero     NVARCHAR(20)      NOT NULL,
    stato      NVARCHAR(15)      NOT NULL
        CONSTRAINT DF_tavoli_stato DEFAULT (N'disponibile'),
    attivo     BIT               NOT NULL
        CONSTRAINT DF_tavoli_attivo DEFAULT (1),
    CONSTRAINT PK_tavoli        PRIMARY KEY (id_tavolo),
    CONSTRAINT UQ_tavoli_numero UNIQUE (numero),
    CONSTRAINT CK_tavoli_stato  CHECK (stato IN (N'disponibile', N'occupato', N'riservato')),
    CONSTRAINT CK_tavoli_attivo_disponibile CHECK (attivo = 1 OR stato = N'disponibile')
);
GO

-- "id_ordine" è il numero progressivo dell'ordine
-- CK_ordini_stato_date lega lo stato alle date: ricevuto e annullato senza date di avanzamento
-- in_preparazione con l'inizio preparazione
-- pronto anche con la data pronto
-- servito anche con la data servito
CREATE TABLE ordini (
    id_ordine                INT IDENTITY(1,1) NOT NULL,
    id_tavolo                INT               NOT NULL,
    stato                    NVARCHAR(20)      NOT NULL
        CONSTRAINT DF_ordini_stato DEFAULT (N'ricevuto'),
    data_creazione           DATETIME2(0)      NOT NULL
        CONSTRAINT DF_ordini_data_creazione DEFAULT (SYSDATETIME()),
    data_inizio_preparazione DATETIME2(0)      NULL,
    data_pronto              DATETIME2(0)      NULL,
    data_servito             DATETIME2(0)      NULL,
    CONSTRAINT PK_ordini         PRIMARY KEY (id_ordine),
    CONSTRAINT FK_ordini_tavoli  FOREIGN KEY (id_tavolo)
        REFERENCES tavoli (id_tavolo),
    CONSTRAINT CK_ordini_stato   CHECK (stato IN
        (N'ricevuto', N'in_preparazione', N'pronto', N'servito', N'annullato')),
    CONSTRAINT CK_ordini_stato_date CHECK (
           (stato = N'ricevuto'        AND data_inizio_preparazione IS NULL     AND data_pronto IS NULL     AND data_servito IS NULL)
        OR (stato = N'in_preparazione' AND data_inizio_preparazione IS NOT NULL AND data_pronto IS NULL     AND data_servito IS NULL)
        OR (stato = N'pronto'          AND data_inizio_preparazione IS NOT NULL AND data_pronto IS NOT NULL AND data_servito IS NULL)
        OR (stato = N'servito'         AND data_inizio_preparazione IS NOT NULL AND data_pronto IS NOT NULL AND data_servito IS NOT NULL)
        OR (stato = N'annullato'       AND data_inizio_preparazione IS NULL     AND data_pronto IS NULL     AND data_servito IS NULL)),
    CONSTRAINT CK_ordini_date_ordinate CHECK (
            (data_inizio_preparazione IS NULL OR data_inizio_preparazione >= data_creazione)
        AND (data_pronto  IS NULL OR data_pronto  >= data_inizio_preparazione)
        AND (data_servito IS NULL OR data_servito >= data_pronto))
);
GO

-- "prezzo_unitario" è copiato dal listino al momento dell'ordine: le variazioni di prezzo non alterano lo storico
CREATE TABLE righe_ordine (
    id_riga          INT IDENTITY(1,1) NOT NULL,
    id_ordine        INT               NOT NULL,
    id_prodotto      INT               NOT NULL,
    quantita         INT               NOT NULL,
    prezzo_unitario  DECIMAL(10,2)     NOT NULL,
    CONSTRAINT PK_righe_ordine          PRIMARY KEY (id_riga),
    CONSTRAINT FK_righe_ordini          FOREIGN KEY (id_ordine)
        REFERENCES ordini (id_ordine),
    CONSTRAINT FK_righe_prodotti        FOREIGN KEY (id_prodotto)
        REFERENCES prodotti (id_prodotto),
    CONSTRAINT CK_righe_quantita        CHECK (quantita >= 1),
    CONSTRAINT CK_righe_prezzo_unitario CHECK (prezzo_unitario >= 0)
);
GO

-- "importo" ha il segno ed è copiato dall'ingrediente al momento dell'ordine: positivo per un'aggiunta, negativo per una rimozione
CREATE TABLE personalizzazioni (
    id_personalizzazione  INT IDENTITY(1,1) NOT NULL,
    id_riga               INT               NOT NULL,
    id_ingrediente        INT               NOT NULL,
    tipo                  NVARCHAR(10)      NOT NULL,
    importo               DECIMAL(10,2)     NOT NULL,
    CONSTRAINT PK_personalizzazioni   PRIMARY KEY (id_personalizzazione),
    CONSTRAINT FK_pers_righe          FOREIGN KEY (id_riga)
        REFERENCES righe_ordine (id_riga),
    CONSTRAINT FK_pers_ingredienti    FOREIGN KEY (id_ingrediente)
        REFERENCES ingredienti (id_ingrediente),
    CONSTRAINT CK_pers_tipo           CHECK (tipo IN (N'aggiunta', N'rimozione')),
    CONSTRAINT CK_pers_importo_segno  CHECK (
           (tipo = N'aggiunta'  AND importo >= 0)
        OR (tipo = N'rimozione' AND importo <= 0))
);
GO

-- Lo stesso ingrediente non si può rimuovere due volte dalla stessa riga
CREATE UNIQUE INDEX UX_pers_rimozione_unica
    ON personalizzazioni (id_riga, id_ingrediente)
    WHERE tipo = N'rimozione';
GO

-- Un ordine ha al massimo un pagamento.
CREATE TABLE pagamenti (
    id_pagamento    INT IDENTITY(1,1) NOT NULL,
    id_ordine       INT               NOT NULL,
    importo         DECIMAL(10,2)     NOT NULL,
    modalita        NVARCHAR(10)      NOT NULL,
    data_pagamento  DATETIME2(0)      NOT NULL
        CONSTRAINT DF_pagamenti_data DEFAULT (SYSDATETIME()),
    CONSTRAINT PK_pagamenti          PRIMARY KEY (id_pagamento),
    CONSTRAINT FK_pagamenti_ordini   FOREIGN KEY (id_ordine)
        REFERENCES ordini (id_ordine),
    CONSTRAINT UQ_pagamenti_ordine   UNIQUE (id_ordine),
    CONSTRAINT CK_pagamenti_importo  CHECK (importo >= 0),
    CONSTRAINT CK_pagamenti_modalita CHECK (modalita IN (N'contanti', N'carta'))
);
GO

-- Indici di supporto alle schermate
CREATE INDEX IX_ordini_stato_creazione ON ordini (stato, data_creazione);   -- coda cucina
CREATE INDEX IX_ordini_tavolo_stato    ON ordini (id_tavolo, stato);        -- ordini del tavolo, cassa
CREATE INDEX IX_ordini_creazione       ON ordini (data_creazione);          -- storico per data
CREATE INDEX IX_righe_ordine_ordine    ON righe_ordine (id_ordine);
CREATE INDEX IX_righe_ordine_prodotto  ON righe_ordine (id_prodotto);       -- prodotti più venduti
CREATE INDEX IX_pers_riga              ON personalizzazioni (id_riga);
CREATE INDEX IX_pagamenti_data         ON pagamenti (data_pagamento);       -- incasso giornaliero
GO

/* ============================================================================
   Viste (i totali sono calcolati, mai memorizzati)
   ============================================================================ */

-- Totale di riga: (prezzo unitario + somma delle personalizzazioni) x quantità
CREATE VIEW v_righe_ordine_totali AS
SELECT  r.id_riga,
        r.id_ordine,
        r.id_prodotto,
        r.quantita,
        r.prezzo_unitario,
        COALESCE(SUM(p.importo), 0)                                    AS somma_personalizzazioni,
        (r.prezzo_unitario + COALESCE(SUM(p.importo), 0)) * r.quantita AS totale_riga
FROM    righe_ordine r
LEFT JOIN personalizzazioni p ON p.id_riga = r.id_riga
GROUP BY r.id_riga, r.id_ordine, r.id_prodotto, r.quantita, r.prezzo_unitario;
GO

-- Totale di ordine: somma dei totali delle righe
CREATE VIEW v_ordini_totali AS
SELECT  id_ordine,
        SUM(totale_riga) AS totale
FROM    v_righe_ordine_totali
GROUP BY id_ordine;
GO

/* ============================================================================
   Trigger per le regole su più tabelle o più righe
   In caso di violazione annullano la transazione e sollevano un errore
   (numeri 50010-50039); in C# si intercetta con SqlException
   ============================================================================ */

-- ordini: non eliminabili (gli annullati restano archiviati)
CREATE TRIGGER trg_ordini_blocca_delete
ON ordini
INSTEAD OF DELETE
AS
BEGIN
    SET NOCOUNT ON;
    THROW 50010, N'Gli ordini non possono essere eliminati: per annullarli usare lo stato ''annullato''.', 1;
END;
GO

-- ordini: inserimento e transizioni di stato
CREATE TRIGGER trg_ordini_regole
ON ordini
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @msg NVARCHAR(300);

    IF NOT EXISTS (SELECT 1 FROM deleted)
    BEGIN
        -- Nuovo ordine: tavolo attivo e stato iniziale 'ricevuto'
        SET @msg = (
            SELECT TOP (1)
                   CASE WHEN t.attivo = 0
                        THEN N'Un tavolo disattivato non può ricevere ordini.'
                        WHEN i.stato <> N'ricevuto'
                        THEN N'Un nuovo ordine deve avere stato ''ricevuto''.'
                   END
            FROM inserted i
            JOIN tavoli t ON t.id_tavolo = i.id_tavolo
            WHERE t.attivo = 0 OR i.stato <> N'ricevuto');
    END
    ELSE IF UPDATE(stato)
    BEGIN
        -- Aggiornamento: solo le transizioni di stato consentite
        SET @msg = (
            SELECT TOP (1)
                   N'Transizione di stato non consentita: da ''' + d.stato + N''' a ''' + i.stato + N'''.'
            FROM inserted i
            JOIN deleted d ON d.id_ordine = i.id_ordine
            WHERE i.stato <> d.stato
              AND NOT (   (d.stato = N'ricevuto'        AND i.stato IN (N'in_preparazione', N'annullato'))
                       OR (d.stato = N'in_preparazione' AND i.stato = N'pronto')
                       OR (d.stato = N'pronto'          AND i.stato = N'servito')));
    END;

    IF @msg IS NOT NULL
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50011, @msg, 1;
    END;
END;
GO

-- righe_ordine: prodotto attivo, ordine non ancora preso in carico,
-- quantità 1 se la riga è personalizzata
CREATE TRIGGER trg_righe_ordine_regole
ON righe_ordine
AFTER INSERT, UPDATE
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @msg NVARCHAR(300);

    IF NOT EXISTS (SELECT 1 FROM deleted)
    BEGIN
        -- Inserimento: ordine ancora 'ricevuto' e prodotto attivo
        SET @msg = (
            SELECT TOP (1)
                   CASE WHEN o.stato <> N'ricevuto'
                        THEN N'Non si possono aggiungere righe a un ordine già preso in carico o chiuso.'
                        WHEN p.attivo = 0
                        THEN N'Un prodotto disattivato non può essere ordinato.'
                   END
            FROM inserted i
            JOIN ordini   o ON o.id_ordine   = i.id_ordine
            JOIN prodotti p ON p.id_prodotto = i.id_prodotto
            WHERE o.stato <> N'ricevuto' OR p.attivo = 0);
    END;

    -- Una riga con personalizzazioni ha sempre quantità 1
    IF @msg IS NULL AND UPDATE(quantita)
       AND EXISTS (SELECT 1
                   FROM inserted i
                   WHERE i.quantita <> 1
                     AND EXISTS (SELECT 1 FROM personalizzazioni z WHERE z.id_riga = i.id_riga))
        SET @msg = N'Una riga con personalizzazioni deve avere quantità 1.';

    IF @msg IS NOT NULL
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50012, @msg, 1;
    END;
END;
GO

-- personalizzazioni: regole su aggiunte e rimozioni
CREATE TRIGGER trg_personalizzazioni_regole
ON personalizzazioni
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @msg NVARCHAR(300);

    SET @msg = (
        SELECT TOP (1)
               CASE
                 WHEN o.stato <> N'ricevuto'
                      THEN N'Non si possono aggiungere personalizzazioni a un ordine già preso in carico o chiuso.'
                 WHEN r.quantita <> 1
                      THEN N'Una riga con personalizzazioni deve avere quantità 1.'
                 WHEN c.personalizzabile = 0
                      THEN N'Questo prodotto non ammette personalizzazioni.'
                 WHEN i.tipo = N'rimozione'
                      AND NOT EXISTS (SELECT 1 FROM prodotti_ingredienti pi
                                      WHERE pi.id_prodotto = r.id_prodotto
                                        AND pi.id_ingrediente = i.id_ingrediente)
                      THEN N'Si può rimuovere solo un ingrediente presente nella ricetta.'
                 WHEN i.tipo = N'aggiunta' AND g.attivo = 0
                      THEN N'Un ingrediente disattivato non può essere aggiunto.'
                 WHEN ABS(i.importo) <> g.importo_personalizzazione
                      THEN N'L''importo della personalizzazione deve coincidere con quello dell''ingrediente.'
               END
        FROM inserted i
        JOIN righe_ordine r ON r.id_riga        = i.id_riga
        JOIN ordini       o ON o.id_ordine      = r.id_ordine
        JOIN prodotti     p ON p.id_prodotto    = r.id_prodotto
        JOIN categorie    c ON c.id_categoria   = p.id_categoria
        JOIN ingredienti  g ON g.id_ingrediente = i.id_ingrediente
        WHERE o.stato <> N'ricevuto'
           OR r.quantita <> 1
           OR c.personalizzabile = 0
           OR (i.tipo = N'rimozione'
               AND NOT EXISTS (SELECT 1 FROM prodotti_ingredienti pi
                               WHERE pi.id_prodotto = r.id_prodotto
                                 AND pi.id_ingrediente = i.id_ingrediente))
           OR (i.tipo = N'aggiunta' AND g.attivo = 0)
           OR ABS(i.importo) <> g.importo_personalizzazione);

    -- Il totale della riga non può essere inferiore a 0
    -- Conviene inserire tutte le personalizzazioni di una riga con un unico INSERT
    IF @msg IS NULL
       AND EXISTS (SELECT 1
                   FROM v_righe_ordine_totali t
                   WHERE t.totale_riga < 0
                     AND t.id_riga IN (SELECT id_riga FROM inserted))
        SET @msg = N'Il prezzo di una riga non può essere inferiore a 0.';

    IF @msg IS NOT NULL
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50013, @msg, 1;
    END;
END;
GO

-- pagamenti: solo ordini serviti, importo uguale al totale dell'ordine
CREATE TRIGGER trg_pagamenti_regole
ON pagamenti
AFTER INSERT
AS
BEGIN
    SET NOCOUNT ON;
    DECLARE @msg NVARCHAR(300);

    SET @msg = (
        SELECT TOP (1)
               CASE WHEN o.stato <> N'servito'
                    THEN N'Si può pagare solo un ordine servito.'
                    WHEN i.importo <> COALESCE(v.totale, 0)
                    THEN N'L''importo del pagamento deve coincidere con il totale dell''ordine.'
               END
        FROM inserted i
        JOIN ordini o ON o.id_ordine = i.id_ordine
        LEFT JOIN v_ordini_totali v ON v.id_ordine = i.id_ordine
        WHERE o.stato <> N'servito'
           OR i.importo <> COALESCE(v.totale, 0));

    IF @msg IS NOT NULL
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50014, @msg, 1;
    END;
END;
GO

-- pagamenti: non modificabili né annullabili
CREATE TRIGGER trg_pagamenti_immutabili
ON pagamenti
INSTEAD OF UPDATE, DELETE
AS
BEGIN
    SET NOCOUNT ON;
    THROW 50015, N'Un pagamento registrato non può essere modificato né annullato.', 1;
END;
GO

-- tavoli: un tavolo occupato non può diventare 'riservato'
CREATE TRIGGER trg_tavoli_regole
ON tavoli
AFTER UPDATE
AS
BEGIN
    SET NOCOUNT ON;

    IF UPDATE(stato)
       AND EXISTS (SELECT 1
                   FROM inserted i
                   JOIN deleted d ON d.id_tavolo = i.id_tavolo
                   WHERE d.stato = N'occupato' AND i.stato = N'riservato')
    BEGIN
        IF @@TRANCOUNT > 0 ROLLBACK TRANSACTION;
        THROW 50016, N'La riserva si può impostare solo su un tavolo disponibile.', 1;
    END;
END;
GO

/* ============================================================================
   Dati di base: le due categorie.
   Prodotti, ingredienti e tavoli sono nello script dei dati di esempio.
   ============================================================================ */
INSERT INTO categorie (nome, personalizzabile)
VALUES (N'pizze', 1),
       (N'bibite', 0);
GO