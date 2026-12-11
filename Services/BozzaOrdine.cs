using IALsPizza.Models;

namespace IALsPizza.Services;

// Ordine in corso di composizione: in memoria, per circuito (nessun accesso al database)
public class BozzaOrdine
{
    private readonly List<RigaBozza> _righe = [];

    public int? IdTavolo { get; private set; }
    public IReadOnlyList<RigaBozza> Righe => _righe;
    public decimal Totale => _righe.Sum(r => r.Totale);

    // Se si passa a un altro tavolo la bozza precedente viene scartata
    public void Avvia(int idTavolo)
    {
        if (IdTavolo == idTavolo) return;
        _righe.Clear();
        IdTavolo = idTavolo;
    }

    public int QuantitaSemplice(int idProdotto) => RigaSemplice(idProdotto)?.Quantita ?? 0;

    public void Aggiungi(ProdottoMenu p)
    {
        var riga = RigaSemplice(p.IdProdotto);
        if (riga is null)
            _righe.Add(new RigaBozza { IdProdotto = p.IdProdotto, Nome = p.Nome, PrezzoUnitario = p.Prezzo });
        else
            riga.Quantita++;
    }

    // Una riga personalizzata ha sempre quantità 1 e non si accorpa con altre
    public void AggiungiPersonalizzata(ProdottoMenu p, IReadOnlyList<PersonalizzazioneBozza> personalizzazioni)
    {
        if (personalizzazioni.Count == 0)
        {
            Aggiungi(p); // Senza modifiche equivale a una pizza semplice
            return;
        }

        _righe.Add(new RigaBozza
        {
            IdProdotto = p.IdProdotto,
            Nome = p.Nome,
            PrezzoUnitario = p.Prezzo,
            Quantita = 1,
            Personalizzazioni = [.. personalizzazioni]
        });
    }

    public void Togli(int idProdotto)
    {
        var riga = RigaSemplice(idProdotto);
        if (riga is null) return;

        if (riga.Quantita > 1) riga.Quantita--;
        else _righe.Remove(riga);
    }

    public void Rimuovi(Guid idRiga) => _righe.RemoveAll(r => r.Id == idRiga);

    public void Svuota()
    {
        _righe.Clear();
        IdTavolo = null;
    }

    // Riga senza personalizzazioni dello stesso prodotto
    private RigaBozza? RigaSemplice(int idProdotto) =>
        _righe.FirstOrDefault(r => r.IdProdotto == idProdotto && r.Personalizzazioni.Count == 0);
}