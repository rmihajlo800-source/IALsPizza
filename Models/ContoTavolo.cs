namespace IALsPizza.Models;

public record OrdineDaPagare(int Numero, decimal Totale);

// Il conto di un tavolo: ordini serviti non pagati, più il flag che blocca il pagamento
public record ContoTavolo(IReadOnlyList<OrdineDaPagare> Ordini, bool HaOrdiniDaServire);

public enum EsitoPagamento
{
    Riuscito,
    OrdiniNonServiti,   // Il tavolo ha ancora ordini non serviti
    ContoCambiato       // Il conto mostrato non è più valido (ordine già pagato o non più servito)
}