using Dapper;
using IALsPizza.Models;
using Microsoft.Data.SqlClient;

namespace IALsPizza.Data;

public class OrdiniRepository(IConfiguration configuration)
{
    private readonly string _connectionString =
        configuration.GetConnectionString("IALsPizza")
        ?? throw new InvalidOperationException("Stringa di connessione 'IALsPizza' mancante.");

    // Ordini del tavolo non ancora pagati; gli annullati solo se di oggi
    // Il totale di ogni riga arriva dalla vista v_righe_ordine_totali
    private const string SqlOrdiniTavolo = @"
        SELECT o.id_ordine AS IdOrdine,
               o.stato     AS Stato,
               r.quantita  AS Quantita,
               p.nome      AS Prodotto,
               (SELECT STRING_AGG(
                           CASE z.tipo WHEN N'rimozione' THEN N'− ' ELSE N'+ ' END + LOWER(g.nome),
                           N', ')
                       WITHIN GROUP (ORDER BY z.tipo DESC, g.nome)
                FROM personalizzazioni z
                JOIN ingredienti g ON g.id_ingrediente = z.id_ingrediente
                WHERE z.id_riga = r.id_riga) AS Personalizzazioni,
               t.totale_riga AS TotaleRiga
        FROM ordini o
        JOIN righe_ordine r ON r.id_ordine  = o.id_ordine
        JOIN prodotti     p ON p.id_prodotto = r.id_prodotto
        JOIN v_righe_ordine_totali t ON t.id_riga = r.id_riga
        WHERE o.id_tavolo = @idTavolo
          AND NOT EXISTS (SELECT 1 FROM pagamenti pg WHERE pg.id_ordine = o.id_ordine)
          AND (o.stato <> N'annullato'
               OR CAST(o.data_creazione AS date) = CAST(SYSDATETIME() AS date))
        ORDER BY o.id_ordine DESC, r.id_riga;";

    // Il tavolo torna disponibile solo se tutti i suoi ordini sono annullati, oppure serviti e pagati
    private const string SqlLiberaTavolo = @"
        UPDATE tavoli
        SET stato = N'disponibile'
        WHERE id_tavolo = @idTavolo
          AND stato = N'occupato'
          AND NOT EXISTS (
                SELECT 1
                FROM ordini o
                WHERE o.id_tavolo = @idTavolo
                  AND NOT (o.stato = N'annullato'
                           OR (o.stato = N'servito'
                               AND EXISTS (SELECT 1 FROM pagamenti pg
                                           WHERE pg.id_ordine = o.id_ordine))));";

    private const string SqlConto = @"
        SELECT o.id_ordine AS Numero,
               v.totale    AS Totale
        FROM ordini o
        JOIN v_ordini_totali v ON v.id_ordine = o.id_ordine
        WHERE o.id_tavolo = @idTavolo
          AND o.stato = N'servito'
          AND NOT EXISTS (SELECT 1 FROM pagamenti pg WHERE pg.id_ordine = o.id_ordine)
        ORDER BY o.id_ordine;

        SELECT CAST(CASE WHEN EXISTS (SELECT 1 FROM ordini
                                      WHERE id_tavolo = @idTavolo
                                        AND stato IN (N'ricevuto', N'in_preparazione', N'pronto'))
                         THEN 1 ELSE 0 END AS bit);";

    // Ordini ricevuto e in_preparazione, dal più vecchio al più recente
    // Le personalizzazioni di ogni riga sono unite in un solo testo con STRING_AGG:
    // prima le rimozioni ('rimozione' > 'aggiunta' in ordine alfabetico, quindi DESC), poi le aggiunte.
    private const string SqlCoda = @"
        SELECT o.id_ordine      AS IdOrdine,
               t.numero         AS Tavolo,
               o.stato          AS Stato,
               o.data_creazione AS DataCreazione,
               r.quantita       AS Quantita,
               p.nome           AS Prodotto,
               (SELECT STRING_AGG(
                           CASE z.tipo WHEN N'rimozione' THEN N'− ' ELSE N'+ ' END + LOWER(g.nome),
                           N', ')
                       WITHIN GROUP (ORDER BY z.tipo DESC, g.nome)
                FROM personalizzazioni z
                JOIN ingredienti g ON g.id_ingrediente = z.id_ingrediente
                WHERE z.id_riga = r.id_riga) AS Personalizzazioni
        FROM ordini o
        JOIN tavoli        t ON t.id_tavolo   = o.id_tavolo
        JOIN righe_ordine  r ON r.id_ordine   = o.id_ordine
        JOIN prodotti      p ON p.id_prodotto = r.id_prodotto
        WHERE o.stato IN (N'ricevuto', N'in_preparazione')
        ORDER BY o.data_creazione, o.id_ordine, r.id_riga;";

    // Ordine, righe, personalizzazioni e stato del tavolo in un'unica transazione
    // Restituisce il numero dell'ordine creato
    public async Task<int> ConfermaAsync(int idTavolo, IReadOnlyList<RigaBozza> righe)
    {
        if (righe.Count == 0)
            throw new InvalidOperationException("Un ordine deve contenere almeno una riga");

        await using var conn = new SqlConnection(_connectionString);
        await conn.OpenAsync();                                  // serve aperta per la transazione
        await using var tx = await conn.BeginTransactionAsync(); // se non si fa Commit, il Dispose annulla tutto

        var idOrdine = await conn.ExecuteScalarAsync<int>(@"
            INSERT INTO ordini (id_tavolo) VALUES (@idTavolo);
            SELECT CAST(SCOPE_IDENTITY() AS int);",
            new { idTavolo }, tx);

        foreach (var riga in righe)
        {
            // Prezzo copiato dal listino al momento dell'ordine
            var idRiga = await conn.ExecuteScalarAsync<int>(@"
                INSERT INTO righe_ordine (id_ordine, id_prodotto, quantita, prezzo_unitario)
                SELECT @idOrdine, id_prodotto, @quantita, prezzo
                FROM prodotti
                WHERE id_prodotto = @idProdotto;
                SELECT CAST(SCOPE_IDENTITY() AS int);",
                new { idOrdine, idProdotto = riga.IdProdotto, quantita = riga.Quantita }, tx);

            // Prima le aggiunte, poi le rimozioni: il totale della riga non scende mai sotto il
            // valore finale, quindi il controllo "totale >= 0" del trigger passa a ogni inserimento.
            foreach (var p in riga.Personalizzazioni.OrderBy(p => p.Tipo == "rimozione"))
            {
                await conn.ExecuteAsync(@"
                    INSERT INTO personalizzazioni (id_riga, id_ingrediente, tipo, importo)
                    SELECT @idRiga, id_ingrediente, @tipo,
                           CASE WHEN @tipo = N'rimozione'
                                THEN -importo_personalizzazione
                                ELSE  importo_personalizzazione END
                    FROM ingredienti
                    WHERE id_ingrediente = @idIngrediente;",
                    new { idRiga, idIngrediente = p.IdIngrediente, tipo = p.Tipo }, tx);
            }
        }

        // Il tavolo diventa occupato alla creazione dell'ordine
        await conn.ExecuteAsync(@"
            UPDATE tavoli
            SET stato = N'occupato'
            WHERE id_tavolo = @idTavolo AND stato <> N'occupato';",
            new { idTavolo }, tx);

        await tx.CommitAsync();
        return idOrdine;
    }

    public async Task<IReadOnlyList<OrdineTavolo>> OrdiniDelTavoloAsync(int idTavolo)
    {
        await using var conn = new SqlConnection(_connectionString);
        var righe = await conn.QueryAsync<RigaOrdineDb>(SqlOrdiniTavolo, new { idTavolo });

        return righe
            .GroupBy(r => r.IdOrdine)
            .Select(g => new OrdineTavolo(
                g.Key,
                g.First().Stato,
                g.Select(r => string.IsNullOrEmpty(r.Personalizzazioni)
                        ? $"{r.Quantita} × {r.Prodotto}"
                        : $"{r.Quantita} × {r.Prodotto} ({r.Personalizzazioni})")
                 .ToList(),
                g.Sum(r => r.TotaleRiga)))
            .ToList();
    }

    // Annulla un ordine ricevuto e, se il tavolo non ha altro da servire o pagare, lo riporta a disponibile
    // Le due modifiche stanno in un'unica transazione
    // Restituisce false se l'ordine non era più 'ricevuto'
    public async Task<bool> AnnullaAsync(int idOrdine, int idTavolo)
    {
        await using var conn = new SqlConnection(_connectionString);
        await conn.OpenAsync();
        await using var tx = await conn.BeginTransactionAsync();

        var righeModificate = await conn.ExecuteAsync(@"
            UPDATE ordini
            SET stato = N'annullato'
            WHERE id_ordine = @idOrdine AND id_tavolo = @idTavolo AND stato = N'ricevuto';",
            new { idOrdine, idTavolo }, tx);

        if (righeModificate != 1)
            return false;   // nessuna modifica: uscendo senza Commit la transazione viene annullata

        await conn.ExecuteAsync(SqlLiberaTavolo, new { idTavolo }, tx);

        await tx.CommitAsync();
        return true;
    }

    // Pronto -> servito, con data e ora di consegna
    public async Task<bool> SegnaServitoAsync(int idOrdine, int idTavolo)
    {
        await using var conn = new SqlConnection(_connectionString);
        var righeModificate = await conn.ExecuteAsync(@"
            UPDATE ordini
            SET stato = N'servito', data_servito = SYSDATETIME()
            WHERE id_ordine = @idOrdine AND id_tavolo = @idTavolo AND stato = N'pronto';",
            new { idOrdine, idTavolo });
        return righeModificate == 1;
    }

    // Lettura del conto
    public async Task<ContoTavolo> ContoAsync(int idTavolo)
    {
        await using var conn = new SqlConnection(_connectionString);
        await conn.OpenAsync();

        // QueryMultiple: più istruzioni SELECT in un solo viaggio, lette in sequenza
        using var risultati = await conn.QueryMultipleAsync(SqlConto, new { idTavolo });
        var ordini = (await risultati.ReadAsync<OrdineDaPagare>()).AsList();
        var haOrdiniDaServire = await risultati.ReadSingleAsync<bool>();

        return new ContoTavolo(ordini, haOrdiniDaServire);
    }

    // Un pagamento per ogni ordine del conto, più lo stato del tavolo, in un'unica transazione
    public async Task<EsitoPagamento> PagaTavoloAsync(int idTavolo, IReadOnlyList<int> idOrdini, string modalita)
    {
        if (idOrdini.Count == 0)
            throw new InvalidOperationException("Il conto non contiene ordini da pagare.");
        if (modalita is not ("contanti" or "carta"))
            throw new ArgumentException("Modalità di pagamento non valida.", nameof(modalita));

        await using var conn = new SqlConnection(_connectionString);
        await conn.OpenAsync();
        await using var tx = await conn.BeginTransactionAsync();   // senza Commit, il Dispose annulla tutto

        try
        {
            // Il pagamento è consentito solo se non restano ordini da servire
            var haDaServire = await conn.ExecuteScalarAsync<bool>(@"
                SELECT CAST(CASE WHEN EXISTS (SELECT 1 FROM ordini
                                              WHERE id_tavolo = @idTavolo
                                                AND stato IN (N'ricevuto', N'in_preparazione', N'pronto'))
                                 THEN 1 ELSE 0 END AS bit);",
                new { idTavolo }, tx);

            if (haDaServire)
                return EsitoPagamento.OrdiniNonServiti;

            // Un'unica INSERT ... SELECT registra tutti i pagamenti. L'importo è il totale dell'ordine
            // la data di incasso è il valore predefinito della colonna.
            var inseriti = await conn.ExecuteAsync(@"
                INSERT INTO pagamenti (id_ordine, importo, modalita)
                SELECT o.id_ordine, v.totale, @modalita
                FROM ordini o
                JOIN v_ordini_totali v ON v.id_ordine = o.id_ordine
                WHERE o.id_tavolo = @idTavolo
                  AND o.stato = N'servito'
                  AND o.id_ordine IN @idOrdini
                  AND NOT EXISTS (SELECT 1 FROM pagamenti pg WHERE pg.id_ordine = o.id_ordine);",
                new { idTavolo, idOrdini, modalita }, tx);

            // Se non si è inserito un pagamento per ogni ordine del conto, qualcosa è cambiato: tutto o niente
            if (inseriti != idOrdini.Count)
                return EsitoPagamento.ContoCambiato;

            // Se non resta nulla da servire o pagare, il tavolo torna disponibile
            await conn.ExecuteAsync(SqlLiberaTavolo, new { idTavolo }, tx);

            await tx.CommitAsync();
            return EsitoPagamento.Riuscito;
        }
        catch (SqlException ex) when (ex.Number is 2627 or 2601)
        {
            // Un altro palmare ha incassato lo stesso ordine
            return EsitoPagamento.ContoCambiato;
        }
    }

    // CUCINA
    public async Task<IReadOnlyList<OrdineCoda>> CodaCucinaAsync()
    {
        await using var conn = new SqlConnection(_connectionString);
        var righe = await conn.QueryAsync<RigaCodaDb>(SqlCoda);

        // Raggruppa le righe piatte per ordine, mantenendo l'ordine della query
        return righe
            .GroupBy(r => r.IdOrdine)
            .Select(g =>
            {
                var prima = g.First();
                var testi = g.Select(r => string.IsNullOrEmpty(r.Personalizzazioni)
                        ? $"{r.Quantita} × {r.Prodotto}"
                        : $"{r.Quantita} × {r.Prodotto} ({r.Personalizzazioni})")
                    .ToList();
                return new OrdineCoda(g.Key, prima.Tavolo, prima.Stato, prima.DataCreazione, testi);
            })
            .ToList();
    }

    // Cambia lo stato: ricevuto -> in_preparazione, con data e ora di inizio preparazione
    public Task<bool> PrendiInCaricoAsync(int idOrdine) =>
        EseguiTransizioneAsync(@"
            UPDATE ordini
            SET stato = N'in_preparazione', data_inizio_preparazione = SYSDATETIME()
            WHERE id_ordine = @idOrdine AND stato = N'ricevuto';", idOrdine);

    // Cambia lo stato: in_preparazione -> pronto, con data e ora
    public Task<bool> SegnaProntoAsync(int idOrdine) =>
        EseguiTransizioneAsync(@"
            UPDATE ordini
            SET stato = N'pronto', data_pronto = SYSDATETIME()
            WHERE id_ordine = @idOrdine AND stato = N'in_preparazione';", idOrdine);

    // Lo stato atteso è verificato nella WHERE
    // Restituisce false se l'ordine non era più nello stato atteso
    private async Task<bool> EseguiTransizioneAsync(string sql, int idOrdine)
    {
        await using var conn = new SqlConnection(_connectionString);
        var righeModificate = await conn.ExecuteAsync(sql, new { idOrdine });
        return righeModificate == 1;
    }
}