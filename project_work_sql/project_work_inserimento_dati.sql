/* ============================================================================
   IAL's Pizza – Dati di esempio
   ============================================================================ */

USE IALsPizza;
GO

-- Tavoli (tutti disponibili e attivi)
INSERT INTO tavoli (numero)
SELECT v.numero
FROM (VALUES (N'1'), (N'2'), (N'3'), (N'4'), (N'5'),
             (N'6'), (N'7'), (N'8'), (N'9'), (N'10')) AS v(numero)
WHERE NOT EXISTS (SELECT 1 FROM tavoli t WHERE t.numero = v.numero);
GO

-- Prodotti: 6 pizze e 4 bibite
INSERT INTO prodotti (id_categoria, nome, prezzo)
SELECT c.id_categoria, v.nome, v.prezzo
FROM (VALUES
        (N'pizze',  N'Margherita',           7.00),
        (N'pizze',  N'Marinara',             6.00),
        (N'pizze',  N'Diavola',              9.00),
        (N'pizze',  N'Capricciosa',         10.00),
        (N'pizze',  N'Prosciutto e funghi',  8.50),
        (N'pizze',  N'Quattro formaggi',     9.50),
        (N'bibite', N'Acqua naturale',       2.00),
        (N'bibite', N'Coca Cola',            3.00),
        (N'bibite', N'Birra piccola chiara', 3.00),
        (N'bibite', N'Birra media chiara',   4.00)
     ) AS v(categoria, nome, prezzo)
JOIN categorie c ON c.nome = v.categoria
WHERE NOT EXISTS (SELECT 1 FROM prodotti p WHERE p.nome = v.nome);
GO

-- Ingredienti (importo = costo di aggiunta = sconto di rimozione)
INSERT INTO ingredienti (nome, importo_personalizzazione)
SELECT v.nome, v.importo
FROM (VALUES
        (N'Pomodoro',         0.50),
        (N'Mozzarella',       1.50),
        (N'Basilico',         0.50),
        (N'Aglio',            0.50),
        (N'Origano',          0.50),
        (N'Salame piccante',  1.50),
        (N'Prosciutto cotto', 1.50),
        (N'Funghi',           1.00),
        (N'Carciofi',         1.00),
        (N'Olive',            0.50),
        (N'Gorgonzola',       1.50),
        (N'Fontina',          1.50),
        (N'Parmigiano',       1.00)
     ) AS v(nome, importo)
WHERE NOT EXISTS (SELECT 1 FROM ingredienti i WHERE i.nome = v.nome);
GO

-- Ricette: ingredienti di ogni pizza
INSERT INTO prodotti_ingredienti (id_prodotto, id_ingrediente)
SELECT p.id_prodotto, i.id_ingrediente
FROM (VALUES
        (N'Margherita',          N'Pomodoro'),
        (N'Margherita',          N'Mozzarella'),
        (N'Margherita',          N'Basilico'),

        (N'Marinara',            N'Pomodoro'),
        (N'Marinara',            N'Aglio'),
        (N'Marinara',            N'Origano'),

        (N'Diavola',             N'Pomodoro'),
        (N'Diavola',             N'Mozzarella'),
        (N'Diavola',             N'Salame piccante'),

        (N'Capricciosa',         N'Pomodoro'),
        (N'Capricciosa',         N'Mozzarella'),
        (N'Capricciosa',         N'Prosciutto cotto'),
        (N'Capricciosa',         N'Funghi'),
        (N'Capricciosa',         N'Carciofi'),
        (N'Capricciosa',         N'Olive'),

        (N'Prosciutto e funghi', N'Pomodoro'),
        (N'Prosciutto e funghi', N'Mozzarella'),
        (N'Prosciutto e funghi', N'Prosciutto cotto'),
        (N'Prosciutto e funghi', N'Funghi'),

        (N'Quattro formaggi',    N'Mozzarella'),
        (N'Quattro formaggi',    N'Gorgonzola'),
        (N'Quattro formaggi',    N'Fontina'),
        (N'Quattro formaggi',    N'Parmigiano')
     ) AS v(prodotto, ingrediente)
JOIN prodotti    p ON p.nome = v.prodotto
JOIN ingredienti i ON i.nome = v.ingrediente
WHERE NOT EXISTS (SELECT 1
                  FROM prodotti_ingredienti x
                  WHERE x.id_prodotto = p.id_prodotto
                    AND x.id_ingrediente = i.id_ingrediente);
GO

-- Verifica: attesi 10 tavoli, 6 pizze, 4 bibite, 13 ingredienti, 23 righe di ricetta
SELECT (SELECT COUNT(*) FROM tavoli)               AS tavoli,
       (SELECT COUNT(*) FROM prodotti p
        JOIN categorie c ON c.id_categoria = p.id_categoria
        WHERE c.nome = N'pizze')                   AS pizze,
       (SELECT COUNT(*) FROM prodotti p
        JOIN categorie c ON c.id_categoria = p.id_categoria
        WHERE c.nome = N'bibite')                  AS bibite,
       (SELECT COUNT(*) FROM ingredienti)          AS ingredienti,
       (SELECT COUNT(*) FROM prodotti_ingredienti) AS righe_ricette;

-- Composizione di ogni pizza
SELECT p.nome AS pizza,
       p.prezzo,
       STRING_AGG(i.nome, N', ') WITHIN GROUP (ORDER BY i.nome) AS ingredienti
FROM prodotti p
JOIN prodotti_ingredienti pi ON pi.id_prodotto = p.id_prodotto
JOIN ingredienti i           ON i.id_ingrediente = pi.id_ingrediente
GROUP BY p.nome, p.prezzo
ORDER BY p.prezzo, p.nome;
GO