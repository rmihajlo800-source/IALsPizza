using Dapper;
using Microsoft.Data.SqlClient;
using IALsPizza.Models;

namespace IALsPizza.Data
{
    public class TavoliRepository(IConfiguration configuration)
    {
        private readonly string _connectionString =
            configuration.GetConnectionString("IALsPizza")
            ?? throw new InvalidOperationException("Stringa di connessione mancante");

        // Seleziono tutti i tavoli che risultano attivi (stato attivo = 1)
        // OrdinePronto (bool) contiene l'indicazione di almeno un ordine pronto
        private const string SqlElenco = @"
        SELECT t.id_tavolo AS IdTavolo,
               t.numero    AS Numero,
               t.stato     AS Stato,
               CAST(CASE WHEN EXISTS (SELECT 1
                                      FROM ordini o
                                      WHERE o.id_tavolo = t.id_tavolo
                                        AND o.stato = N'pronto')
                         THEN 1 ELSE 0 END AS bit) AS OrdinePronto
        FROM tavoli t
        WHERE t.attivo = 1
        ORDER BY CASE WHEN TRY_CAST(t.numero AS INT) IS NULL THEN 1 ELSE 0 END,
                 TRY_CAST(t.numero AS INT),
                 t.numero;";

        // Ritorna elenco tavoli attivi
        public async Task<IReadOnlyList<TavoloElenco>> ElencoAttiviAsync()
        {
            await using var conn = new SqlConnection(_connectionString);
            var tavoli = await conn.QueryAsync<TavoloElenco>(SqlElenco);
            return tavoli.AsList();
        }

        // Riserva un tavolo disponibile
        public Task<bool> RiservaAsync(int idTavolo) =>
            CambiaStatoAsync(idTavolo, atteso: "disponibile", nuovo: "riservato");
        // Rimuove la riserva
        public Task<bool> LiberaAsync(int idTavolo) =>
            CambiaStatoAsync(idTavolo, atteso: "riservato", nuovo: "disponibile");

        // Verifica lo stato del tavolo al momento dell'operazione
        // Restituisce 'false' se il tavolo non era più nello stato 'atteso'
        private async Task<bool> CambiaStatoAsync(int idTavolo, string atteso, string nuovo)
        {
            const string sql = @"
            UPDATE tavoli
            SET stato = @nuovo
            WHERE id_tavolo = @idTavolo AND stato = @atteso AND attivo = 1;";

            await using var conn = new SqlConnection(_connectionString);
            var righeModificate = await conn.ExecuteAsync(sql, new { idTavolo, atteso, nuovo });
            return righeModificate == 1;
        }
    }
}
