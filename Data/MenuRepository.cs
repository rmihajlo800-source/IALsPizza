using Dapper;
using IALsPizza.Models;
using Microsoft.Data.SqlClient;

namespace IALsPizza.Data;

public class MenuRepository(IConfiguration configuration)
{
    private readonly string _connectionString =
        configuration.GetConnectionString("IALsPizza")
        ?? throw new InvalidOperationException("Stringa di connessione 'IALsPizza' mancante");

    // Seleziono tutti i prodotti che risultano attivi (stato attivo = 1)
    // L'ordine è quello di inserimento
    private const string SqlProdotti = @"
        SELECT p.id_prodotto     AS IdProdotto,
               p.nome            AS Nome,
               p.prezzo          AS Prezzo,
               c.nome            AS Categoria,
               c.personalizzabile AS Personalizzabile
        FROM prodotti p
        JOIN categorie c ON c.id_categoria = p.id_categoria
        WHERE p.attivo = 1
        ORDER BY p.id_prodotto;";

    public async Task<IReadOnlyList<ProdottoMenu>> ProdottiAttiviAsync()
    {
        await using var conn = new SqlConnection(_connectionString);
        var prodotti = await conn.QueryAsync<ProdottoMenu>(SqlProdotti);
        return prodotti.AsList();
    }

    // Prodotto attivo e personalizzabile: null se non esiste o se è disattivato o se è una bibita
    private const string SqlProdottoPersonalizzabile = @"
        SELECT p.id_prodotto      AS IdProdotto,
               p.nome             AS Nome,
               p.prezzo           AS Prezzo,
               c.nome             AS Categoria,
               c.personalizzabile AS Personalizzabile
        FROM prodotti p
        JOIN categorie c ON c.id_categoria = p.id_categoria
        WHERE p.id_prodotto = @idProdotto
          AND p.attivo = 1
          AND c.personalizzabile = 1;";

    public async Task<ProdottoMenu?> ProdottoPersonalizzabileAsync(int idProdotto)
    {
        await using var conn = new SqlConnection(_connectionString);
        return await conn.QueryFirstOrDefaultAsync<ProdottoMenu>(SqlProdottoPersonalizzabile, new { idProdotto });
    }

    // Ingredienti utili per adattare una pizza: quelli attivi
    // e quelli della ricetta anche se disattivati
    private const string SqlIngredientiPizza = @"
        SELECT g.id_ingrediente AS IdIngrediente,
               g.nome           AS Nome,
               g.importo_personalizzazione AS Importo,
               g.attivo         AS Attivo,
               CAST(CASE WHEN EXISTS (SELECT 1 FROM prodotti_ingredienti pi
                                      WHERE pi.id_prodotto = @idProdotto
                                        AND pi.id_ingrediente = g.id_ingrediente)
                         THEN 1 ELSE 0 END AS bit) AS InRicetta
        FROM ingredienti g
        WHERE g.attivo = 1
           OR EXISTS (SELECT 1 FROM prodotti_ingredienti pi
                      WHERE pi.id_prodotto = @idProdotto
                        AND pi.id_ingrediente = g.id_ingrediente)
        ORDER BY g.nome;";

    public async Task<IReadOnlyList<IngredienteAdatta>> IngredientiPerProdottoAsync(int idProdotto)
    {
        await using var conn = new SqlConnection(_connectionString);
        var ingredienti = await conn.QueryAsync<IngredienteAdatta>(SqlIngredientiPizza, new { idProdotto });
        return ingredienti.AsList();
    }
}